function text = dump(file)
%DUMP  A meld or wall as canonical JSON (recon-spec fixtures/README.md).
%   recon.dump(FILE) prints FILE (a path, URL or bytes, as recon.open takes) as the canonical
%   JSON the recon-spec conformance fixtures and read/write matrix compare: format, metadata,
%   every table's variables (after transforms) with their metadata, and every object's metadata
%   and fields. TEXT = recon.dump(FILE) returns it instead, as UTF-8 bytes (uint8).
%   Variables whose data is missing (6.4) are left out.
%
%   See also recon.open.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

r = recon.open(file);
parts = {'{"format":', json(r.Format), ',"metadata":', json(r.Metadata), ',"tables":{'};
for k = 1:numel(r.TableNames)
    t = r.table(r.TableNames{k});
    if k > 1
        parts{end + 1} = ','; %#ok<AGROW>
    end
    parts = [parts, {json(t.Name), ':{"metadata":', json(t.Metadata), ',"variables":{'}]; %#ok<AGROW>
    available = t.Variables(cellfun(@(v) t.isAvailable(v), t.Variables));
    values = t.columns(available);   % one read (and one gunzip) for the table
    for j = 1:numel(available)
        v = available{j};
        if j > 1
            parts{end + 1} = ','; %#ok<AGROW>
        end
        parts = [parts, {json(v), ':{"metadata":', json(t.variableMetadata(v)), ...
            ',"values":', column(values{j}), '}'}]; %#ok<AGROW>
    end
    parts{end + 1} = '}}'; %#ok<AGROW>
end
parts{end + 1} = '},"objects":{';
for k = 1:numel(r.ObjectNames)
    o = r.object(r.ObjectNames{k});
    if k > 1
        parts{end + 1} = ','; %#ok<AGROW>
    end
    parts = [parts, {json(o.Name), ':{"metadata":', json(o.Metadata), ',"fields":', ...
        json(o.fields()), '}'}]; %#ok<AGROW>
end
parts{end + 1} = '}}';
bytes = utf8([parts{:}]);
if nargout > 0
    text = bytes;
else
    fwrite(1, [bytes, uint8(10)], 'uint8');
end
end

function b = utf8(s)
if recon.internal.is_octave()
    b = uint8(s);   % Octave characters are UTF-8 bytes already
else
    b = unicode2native(s, 'UTF-8');
end
end

function s = column(c)
% A variable's values: always a JSON array
if iscell(c)
    items = cellfun(@json, reshape(c, 1, []), 'UniformOutput', false);
    s = ['[' strjoin(items, ',') ']'];
elseif islogical(c)
    words = {'false', 'true'};
    s = ['[' strjoin(words(double(reshape(c, 1, [])) + 1), ',') ']'];
elseif isinteger(c)
    s = ['[' strjoin(arrayfun(@int_text, reshape(c, 1, []), 'UniformOutput', false), ',') ']'];
else
    c = double(reshape(c, 1, []));
    if all(isfinite(c))
        s = sprintf('%.17g,', c);
        s = ['[' s(1:end - 1) ']'];
    else
        s = ['[' strjoin(arrayfun(@number, c, 'UniformOutput', false), ',') ']'];
    end
end
if isempty(c)
    s = '[]';
end
end

function s = json(v)
if isa(v, 'recon.msgpack.Map')
    keys = v.Keys;
    values = v.Values;
    items = cell(1, numel(keys));
    for k = 1:numel(keys)
        items{k} = [text(keys{k}) ':' json(values{k})];
    end
    s = ['{' strjoin(items, ',') '}'];
elseif ischar(v)
    s = text(v);
elseif iscell(v)
    items = cellfun(@json, reshape(v, 1, []), 'UniformOutput', false);
    s = ['[' strjoin(items, ',') ']'];
elseif isempty(v) && isa(v, 'double')
    s = 'null';
elseif islogical(v) && isscalar(v)
    if v
        s = 'true';
    else
        s = 'false';
    end
elseif isinteger(v) && isscalar(v)
    s = int_text(v);
elseif isnumeric(v) && isscalar(v)
    s = number(double(v));
elseif isa(v, 'uint8')
    s = column(v);   % bin: its bytes as numbers
else
    error('recon:dump:value', 'Cannot write a %s as JSON', class(v));
end
end

function s = int_text(x)
% 64-bit integers exactly: sprintf would go through a double
if x >= 0
    s = digits(uint64(x));
else
    s = ['-' digits(uint64(-(x + 1)) + 1)];
end
end

function s = digits(x)
% The decimal digits of a uint64, exactly: Octave divides and prints uint64 through doubles, so
% the number is divided by 10^4 as four 16-bit limbs, every step exact in a double
limbs = double(bitand(bitshift(x, [-48 -32 -16 0]), uint64(65535)));
groups = {};
while any(limbs)
    r = 0;
    for k = 1:4
        cur = r * 65536 + limbs(k);
        limbs(k) = floor(cur / 10000);
        r = cur - limbs(k) * 10000;
    end
    groups{end + 1} = r; %#ok<AGROW>
end
if isempty(groups)
    s = '0';
    return
end
s = sprintf('%d', groups{end});
for k = numel(groups) - 1:-1:1
    s = [s sprintf('%04d', groups{k})]; %#ok<AGROW>
end
end

function s = number(x)
if isnan(x)
    s = 'NaN';
elseif isinf(x)
    if x > 0
        s = 'Infinity';
    else
        s = '-Infinity';
    end
else
    s = sprintf('%.17g', x);
end
end

function s = text(v)
v = strrep(v, '\', '\\');
v = strrep(v, '"', '\"');
s = v;
control = double(s) < 32;
if any(control)
    out = cell(1, numel(s));
    for k = 1:numel(s)
        if control(k)
            out{k} = sprintf('\\u%04x', double(s(k)));
        else
            out{k} = s(k);
        end
    end
    s = [out{:}];
end
s = ['"' s '"'];
end

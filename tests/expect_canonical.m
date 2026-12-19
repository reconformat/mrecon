% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function expect_canonical(expected, actual)
%EXPECT_CANONICAL  Fails unless ACTUAL matches EXPECTED as recon-spec's tools/compare.py says.
%   Maps compare by key in any order, arrays element by element (a typed column counts as an
%   array), numbers by value exactly (1 equals 1.0, integers beyond 2^53 exactly, float 32 by
%   the double it widens to); booleans are never numbers.
problems = compare(expected, actual, '$', {});
if ~isempty(problems)
    shown = problems(1:min(end, 10));
    error('tests:canonical', '%d differences:\n  %s', numel(problems), strjoin(shown, '\n  '));
end
end

function out = compare(e, a, path, out)
if numel(out) > 20
    return
end
if isa(e, 'recon.msgpack.Map')
    if ~isa(a, 'recon.msgpack.Map')
        out{end + 1} = sprintf('%s: expected a map, got %s', path, class(a));
        return
    end
    ek = e.Keys;
    ak = a.Keys;
    chars = cellfun('isclass', ak, 'char');
    for k = reshape(find(~chars), 1, [])
        out{end + 1} = sprintf('%s: unexpected key %s', path, describe(ak{k})); %#ok<AGROW>
    end
    ak = ak(chars);
    av = a.Values(chars);
    [found, where] = ismember(ek, ak);
    for k = reshape(find(~found), 1, [])
        out{end + 1} = sprintf('%s: missing key "%s"', path, ek{k}); %#ok<AGROW>
    end
    for k = reshape(find(~ismember(ak, ek)), 1, [])
        out{end + 1} = sprintf('%s: unexpected key %s', path, describe(ak{k})); %#ok<AGROW>
    end
    for k = reshape(find(found), 1, [])
        out = compare(e.Values{k}, av{where(k)}, [path '.' ek{k}], out);
    end
elseif iscell(e)
    if ~(iscell(a) || ((isnumeric(a) || islogical(a)) && ~isa(a, 'uint8') && isvector(a)) ...
            || ((isnumeric(a) || islogical(a)) && isempty(a)))
        out{end + 1} = sprintf('%s: expected an array, got %s', path, describe(a));
        return
    end
    if numel(e) ~= numel(a)
        out{end + 1} = sprintf('%s: expected %d items, got %d', path, numel(e), numel(a));
        return
    end
    if same_column(e, a)
        return
    end
    for k = 1:numel(e)
        if iscell(a)
            item = a{k};
        else
            item = a(k);
        end
        out = compare(e{k}, item, sprintf('%s[%d]', path, k - 1), out);
        if numel(out) > 20
            return
        end
    end
elseif islogical(e)
    if ~islogical(a) || ~isscalar(a) || a ~= e
        out{end + 1} = sprintf('%s: expected %s, got %s', path, describe(e), describe(a));
    end
elseif isnumeric(e) && isempty(e)
    if ~(isnumeric(a) && isempty(a) && isa(a, 'double'))
        out{end + 1} = sprintf('%s: expected null, got %s', path, describe(a));
    end
elseif isnumeric(e)
    if ~isnumeric(a) || ~isscalar(a) || isa(a, 'uint8') || ~same_number(e, a)
        out{end + 1} = sprintf('%s: expected %s, got %s', path, describe(e), describe(a));
    end
elseif ischar(e)
    if ~ischar(a) || ~strcmp(e, a)
        out{end + 1} = sprintf('%s: expected %s, got %s', path, describe(e), describe(a));
    end
else
    out{end + 1} = sprintf('%s: cannot compare %s', path, class(e));
end
end

function tf = same_column(e, a)
% A quick check of a typed column against an array of plain numbers or booleans; false means
% "compare element by element", which also says where they differ
tf = false;
if iscell(a) || isempty(e) || ~all(cellfun('prodofsize', e) == 1)
    return
end
if islogical(a)
    tf = all(cellfun('isclass', e, 'logical')) && isequal([e{:}], reshape(a, 1, []));
    return
end
isd = cellfun('isclass', e, 'double');
isi = cellfun('isclass', e, 'int64');
if ~isa(a, 'double') || ~all(isd | isi)
    return
end
ev = zeros(1, numel(e));
ev(isd) = [e{isd}];
iv = [e{isi}];
if any(abs(double(iv)) > 2 ^ 53)
    return
end
ev(isi) = double(iv);
tf = isequal(ev, reshape(a, 1, []));
end

function tf = same_number(x, y)
x = widen(x);
y = widen(y);
if isa(x, 'double') && isa(y, 'double')
    tf = x == y;
elseif isa(x, 'double') || isa(y, 'double')
    if isa(y, 'double')
        [x, y] = deal(y, x);
    end
    % x is a double, y an integer beyond 2^53: equal only if x is that integer exactly
    if x ~= floor(x) || ~isfinite(x)
        tf = false;
    elseif isa(y, 'uint64')
        tf = x >= 0 && x < 2 ^ 64 && uint64(x) == y;
    else
        tf = x >= -2 ^ 63 && x < 2 ^ 63 && int64(x) == y;
    end
else
    tf = strcmp(class(x), class(y)) && x == y;
end
end

function v = widen(v)
% Integers a double holds exactly become doubles; float 32 widens
if isa(v, 'single')
    v = double(v);
elseif isinteger(v)
    if isa(v, 'uint64') && v > uint64(2 ^ 53)
        return
    elseif isa(v, 'int64') && (v > int64(2 ^ 53) || v < -int64(2 ^ 53))
        return
    end
    v = double(v);
end
end

function s = describe(v)
if ischar(v)
    s = ['"' v '"'];
elseif (isnumeric(v) || islogical(v)) && isscalar(v)
    if isinteger(v)
        s = sprintf('%s %d', class(v), v);
    else
        s = sprintf('%s %.17g', class(v), v);
    end
else
    s = sprintf('%s %s', class(v), mat2str(size(v)));
end
end

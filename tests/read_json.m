% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function value = read_json(path)
%READ_JSON  Reads a JSON file as the readers' values, keeping 64-bit integers exact.
%   VALUE = read_json(PATH): objects become recon.msgpack.Map, arrays 1xN cells, integers int64
%   (uint64 beyond int64), other numbers double (NaN and Infinity as Python writes them), null
%   [], true and false logical, strings char. jsondecode would round big integers and merge
%   arrays into matrices and structs.
fid = fopen(path, 'r');
if fid < 0
    error('tests:json', 'Cannot open %s', path);
end
% Bytes, decoded as the readers decode strings (MATLAB's fread '*char' garbles characters
% outside the BMP)
text = recon.internal.utf8_decode(reshape(fread(fid, Inf, '*uint8'), 1, []));
fclose(fid);
tokens = regexp(text, ['"(?:[^"\\]|\\.)*"|-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?' ...
    '|NaN|-?Infinity|true|false|null|[\[\]{},:]'], 'match');
[value, k] = parse(tokens, 1);
if k <= numel(tokens)
    error('tests:json', 'Trailing JSON in %s', path);
end
end

function [v, k] = parse(tokens, k)
t = tokens{k};
k = k + 1;
switch t(1)
    case '{'
        keys = cell(1, 0);
        values = cell(1, 0);
        if tokens{k}(1) == '}'
            v = recon.msgpack.Map(keys, values);
            k = k + 1;
            return
        end
        while true
            keys{end + 1} = str(tokens{k}); %#ok<AGROW>
            [values{end + 1}, k] = parse(tokens, k + 2); %#ok<AGROW> skips the ':'
            k = k + 1;
            if tokens{k - 1}(1) == '}'
                break
            end
        end
        v = recon.msgpack.Map(keys, values);
    case '['
        v = cell(1, 0);
        if tokens{k}(1) == ']'
            k = k + 1;
            return
        end
        while true
            [v{end + 1}, k] = parse(tokens, k); %#ok<AGROW>
            k = k + 1;
            if tokens{k - 1}(1) == ']'
                break
            end
        end
    case '"'
        v = str(t);
    case 't'
        v = true;
    case 'f'
        v = false;
    case 'n'
        v = [];
    otherwise
        v = number(t);
end
end

function v = number(t)
if strcmp(t, 'NaN')
    v = NaN;
elseif strcmp(t, 'Infinity')
    v = Inf;
elseif strcmp(t, '-Infinity')
    v = -Inf;
elseif any(t == '.' | t == 'e' | t == 'E')
    v = str2double(t);
else
    digits = t(t >= '0' & t <= '9') - '0';
    if t(1) == '-'
        v = int64(0);
        for d = digits
            v = v * 10 - d;
        end
    else
        v = uint64(0);
        for d = digits
            v = v * 10 + d;
        end
        if v <= uint64(intmax('int64'))
            v = int64(v);
        end
    end
end
end

function s = str(t)
s = t(2:end - 1);
if isempty(s)
    s = '';  % 0x0, as recon.msgpack.unpack gives (Octave's strcmp tells the sizes apart)
    return
end
if ~any(s == '\')
    return
end
out = '';
j = 1;
while j <= numel(s)
    c = s(j);
    if c ~= '\'
        out(end + 1) = c; %#ok<AGROW>
        j = j + 1;
        continue
    end
    e = s(j + 1);
    j = j + 2;
    switch e
        case 'n'
            out(end + 1) = char(10); %#ok<AGROW>
        case 't'
            out(end + 1) = char(9); %#ok<AGROW>
        case 'r'
            out(end + 1) = char(13); %#ok<AGROW>
        case 'b'
            out(end + 1) = char(8); %#ok<AGROW>
        case 'f'
            out(end + 1) = char(12); %#ok<AGROW>
        case 'u'
            code = hex2dec(s(j:j + 3));
            j = j + 4;
            if code >= 55296 && code <= 56319 && j + 5 <= numel(s) && s(j) == '\'
                low = hex2dec(s(j + 2:j + 5));
                code = 65536 + (code - 55296) * 1024 + (low - 56320);
                j = j + 6;
            end
            out = [out, from_code(code)]; %#ok<AGROW>
        otherwise
            out(end + 1) = e; %#ok<AGROW>
    end
end
s = out;
end

function c = from_code(code)
% One code point as the platform's characters: UTF-8 bytes in Octave, UTF-16 in MATLAB
if code < 128
    b = code;
elseif code < 2048
    b = [192 + floor(code / 64), 128 + mod(code, 64)];
elseif code < 65536
    b = [224 + floor(code / 4096), 128 + mod(floor(code / 64), 64), 128 + mod(code, 64)];
else
    b = [240 + floor(code / 262144), 128 + mod(floor(code / 4096), 64), ...
        128 + mod(floor(code / 64), 64), 128 + mod(code, 64)];
end
c = recon.internal.utf8_decode(uint8(b));
end

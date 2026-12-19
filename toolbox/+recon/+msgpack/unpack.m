function [value, next] = unpack(bytes, pos)
%UNPACK  Decodes one msgpack value from a byte array.
%   [VALUE, NEXT] = recon.msgpack.unpack(BYTES, POS) decodes the value that starts at BYTES(POS)
%   (POS is 1-based, default 1) and returns the position just after it. BYTES is a uint8 vector.
%
%   msgpack values become:
%     nil               []  (0x0 double)
%     boolean           logical scalar
%     integer           int64 scalar, or uint64 when above intmax('int64'): every value exact
%     float 32 / 64     single / double scalar
%     str               char row vector, from UTF-8 (invalid bytes become U+FFFD)
%     bin               uint8 row vector
%     array             1xN cell (so a one-element array stays an array)
%     map               recon.msgpack.Map, keys in file order (a repeated key keeps its first
%                       position and its last value, as pyrecon's dict does)
%   ext values are refused: recon defines none (CLARIFICATIONS.md 2.3.2).
%
%   Errors: recon:msgpack:truncated (the data ends inside the value; containers longer than the
%   bytes left are refused before anything is allocated), recon:msgpack:ext,
%   recon:msgpack:invalid (the never-used byte 0xc1).
%
%   See also recon.msgpack.decode, recon.msgpack.unpack_column, recon.msgpack.encode.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if nargin < 2
    pos = 1;
end
if ~isa(bytes, 'uint8')
    error('recon:msgpack:type', 'msgpack data must be a uint8 vector, not %s', class(bytes));
end
bytes = reshape(bytes, 1, []);
[value, next] = item(bytes, pos, numel(bytes));
end

function [v, p] = item(b, p, n)
% Scalars are read with reversed indexing and typecast, not swapbytes (an M-file in Octave),
% and without helper calls: this function runs once per value
if p > n
    truncated(p);
end
c = double(b(p));
p = p + 1;
if c <= 127
    v = int64(c);
elseif c >= 224
    v = int64(c - 256);
elseif c >= 160 && c <= 191
    e = p + c - 161;
    if e > n
        truncated(p);
    end
    if e < p
        v = '';
    else
        s = b(p:e);
        if all(s < 128)
            v = char(s);
        else
            v = recon.internal.utf8_decode(s);
        end
    end
    p = e + 1;
elseif c <= 143
    [v, p] = map(b, p, n, c - 128);
elseif c <= 159
    [v, p] = array(b, p, n, c - 144);
else
    switch c
        case 192
            v = [];
        case 194
            v = false;
        case 195
            v = true;
        case 203
            if p + 7 > n
                truncated(p);
            end
            v = typecast(b(p + 7:-1:p), 'double');
            p = p + 8;
        case 202
            if p + 3 > n
                truncated(p);
            end
            v = typecast(b(p + 3:-1:p), 'single');
            p = p + 4;
        case 204
            if p > n
                truncated(p);
            end
            v = int64(b(p));
            p = p + 1;
        case 205
            if p + 1 > n
                truncated(p);
            end
            v = int64(double(b(p)) * 256 + double(b(p + 1)));
            p = p + 2;
        case 206
            if p + 3 > n
                truncated(p);
            end
            v = int64(typecast(b(p + 3:-1:p), 'uint32'));
            p = p + 4;
        case 207
            if p + 7 > n
                truncated(p);
            end
            v = typecast(b(p + 7:-1:p), 'uint64');
            if b(p) < 128
                v = int64(v);
            end
            p = p + 8;
        case 208
            if p > n
                truncated(p);
            end
            v = int64(typecast(b(p), 'int8'));
            p = p + 1;
        case 209
            if p + 1 > n
                truncated(p);
            end
            v = int64(typecast(b(p + 1:-1:p), 'int16'));
            p = p + 2;
        case 210
            if p + 3 > n
                truncated(p);
            end
            v = int64(typecast(b(p + 3:-1:p), 'int32'));
            p = p + 4;
        case 211
            if p + 7 > n
                truncated(p);
            end
            v = typecast(b(p + 7:-1:p), 'int64');
            p = p + 8;
        case {196, 197, 198}
            [len, p] = count(b, p, n, 2 ^ (c - 196));
            if p + len - 1 > n
                truncated(p);
            end
            v = b(p:p + len - 1);
            p = p + len;
        case {217, 218, 219}
            [len, p] = count(b, p, n, 2 ^ (c - 217));
            [v, p] = str(b, p, n, len);
        case {220, 221}
            [len, p] = count(b, p, n, 2 * (c - 219));
            [v, p] = array(b, p, n, len);
        case {222, 223}
            [len, p] = count(b, p, n, 2 * (c - 221));
            [v, p] = map(b, p, n, len);
        case 193
            error('recon:msgpack:invalid', 'Found the never-used msgpack byte 0xc1 at byte %d', p - 1);
        otherwise
            error('recon:msgpack:ext', ...
                'Found a msgpack ext value at byte %d, which recon does not use', p - 1);
    end
end
end

function [len, p] = count(b, p, n, w)
% A big-endian unsigned length of W bytes
if p + w - 1 > n
    truncated(p);
end
len = 0;
for k = 0:w - 1
    len = len * 256 + double(b(p + k));
end
p = p + w;
end

function truncated(p)
error('recon:msgpack:truncated', 'The msgpack data ends early, at byte %d', p);
end

function [v, p] = str(b, p, n, len)
if p + len - 1 > n
    truncated(p);
end
if len == 0
    v = '';
    return
end
s = b(p:p + len - 1);
p = p + len;
if all(s < 128)
    v = char(s);
else
    v = recon.internal.utf8_decode(s);
end
end

function [v, p] = array(b, p, n, len)
% Each element takes at least one byte: refuse impossible lengths before allocating
if len > n - p + 1
    truncated(p);
end
v = cell(1, len);
for k = 1:len
    [v{k}, p] = item(b, p, n);
end
end

function [v, p] = map(b, p, n, len)
if 2 * len > n - p + 1
    truncated(p);
end
keys = cell(1, len);
values = cell(1, len);
for k = 1:len
    % Keys are nearly always short strings: read them here, without a call
    if p > n
        truncated(p);
    end
    c = double(b(p));
    if c >= 160 && c <= 191
        e = p + c - 160;
        if e > n
            truncated(p + 1);
        end
        if e == p
            keys{k} = '';
        else
            s = b(p + 1:e);
            if all(s < 128)
                keys{k} = char(s);
            else
                keys{k} = recon.internal.utf8_decode(s);
            end
        end
        p = e + 1;
    else
        [keys{k}, p] = item(b, p, n);
    end
    [values{k}, p] = item(b, p, n);
end
v = recon.msgpack.Map(keys, values);
end

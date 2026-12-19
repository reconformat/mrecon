function [values, next] = unpack_column(bytes, pos)
%UNPACK_COLUMN  Decodes a msgpack array of scalars into one typed row vector.
%   [VALUES, NEXT] = recon.msgpack.unpack_column(BYTES, POS) decodes the array that starts at
%   BYTES(POS) (default 1) and returns the position just after it. When every element is a
%   number, or every element a boolean, VALUES is a row vector:
%     all float 32                      single
%     floats (any mix with integers)    double
%     all integers                      int64, or uint64 when some are above intmax('int64')
%                                       and none is negative
%     all booleans                      logical
%   Otherwise (nil, strings, nested values, booleans mixed with numbers, or integers that
%   neither class holds) VALUES is a 1xN cell of values as recon.msgpack.unpack decodes them.
%
%   Numbers are decoded without a loop over the values: one pass finds where each starts, then
%   each msgpack format is converted at once, so a column of a million float 64s is one
%   typecast.
%
%   See also recon.msgpack.unpack.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if nargin < 2
    pos = 1;
end
if ~isa(bytes, 'uint8')
    error('recon:msgpack:type', 'msgpack data must be a uint8 vector, not %s', class(bytes));
end
b = reshape(bytes, 1, []);
n = numel(b);
[len, p] = header(b, pos, n);
if len > n - p + 1
    error('recon:msgpack:truncated', 'The msgpack data ends early, at byte %d', p);
end
if len == 0
    values = cell(1, 0);
    next = p;
    return
end

% Fast path: every element in one fixed-width format
c = b(p);
w = widths();
wc = w(double(c) + 1);
if wc > 1 && c ~= 192
    last = p + wc * (len - 1);
    if last + wc - 1 <= n && all(b(p:wc:last) == c)
        starts = p:wc:last;
        values = convert(b, starts, repmat(c, 1, len));
        if ~iscell(values)
            next = last + wc;
            return
        end
    end
end

% Where each element starts, while all are fixed-width scalars, without a loop over them
starts = chain(b, p, n, len, w);
sizes = zeros(1, len);
inside = starts <= n;
sizes(inside) = w(double(b(starts(inside))) + 1);
if all(inside) && all(sizes > 0)
    q = starts(end) + sizes(end);
    if q - 1 > n
        error('recon:msgpack:truncated', 'The msgpack data ends early, at byte %d', n + 1);
    end
    values = convert(b, starts, b(starts));
    if ~iscell(values)
        next = q;
        return
    end
elseif ~all(inside) && all(sizes(inside) > 0)
    error('recon:msgpack:truncated', 'The msgpack data ends early, at byte %d', n + 1);
end

% Anything else, one value at a time
values = cell(1, len);
q = p;
for k = 1:len
    [values{k}, q] = recon.msgpack.unpack(b, q);
end
next = q;
end

function starts = chain(b, p, n, len, w)
% The first LEN positions of the chain P, next(P), next(next(P)), ..., where next(i) is i plus
% the size of the scalar starting at byte i. next is known for every byte at once, so the chain
% is built by pointer doubling: log2(LEN) vectorised steps instead of a loop over the elements.
% Positions past the data are n + 1; a byte that starts no fixed-width scalar (size 0) points
% to itself, so the chain stops there and the caller sees it.
sentinel = n + 1;
jump = [(1:n) + w(double(b) + 1), sentinel];
jump(jump > sentinel) = sentinel;
starts = p;
while numel(starts) < len
    starts = [starts, jump(starts)]; %#ok<AGROW> doubles each time
    if numel(starts) < len
        jump = jump(jump);
    end
end
starts = starts(1:len);
end

function [len, p] = header(b, p, n)
if p > n
    error('recon:msgpack:truncated', 'The msgpack data ends early, at byte %d', p);
end
c = double(b(p));
if c >= 144 && c <= 159
    len = c - 144;
    p = p + 1;
elseif c == 220 && p + 2 <= n
    len = double(b(p + 1)) * 256 + double(b(p + 2));
    p = p + 3;
elseif c == 221 && p + 4 <= n
    len = double(swapbytes(typecast(b(p + 1:p + 4), 'uint32')));
    p = p + 5;
elseif c == 220 || c == 221
    error('recon:msgpack:truncated', 'The msgpack data ends early, at byte %d', p + 1);
else
    error('recon:msgpack:notArray', 'Expected a msgpack array at byte %d', p);
end
end

function w = widths()
% The size in bytes of each fixed-size scalar format, by first byte; 0 for anything else
persistent table
if isempty(table)
    table = zeros(1, 256);
    table(1:128) = 1;     % positive fixint
    table(225:256) = 1;   % negative fixint
    table(193) = 1;       % nil
    table(195:196) = 1;   % false, true
    table(203) = 5;       % float 32
    table(204) = 9;       % float 64
    table(205:208) = [2 3 5 9];   % uint 8-64
    table(209:212) = [2 3 5 9];   % int 8-64
end
w = table;
end

function values = convert(b, starts, m)
% Converts scalars of known starts and first bytes, or returns {} if they do not form one
% typed vector (the caller then decodes one value at a time)
len = numel(starts);
isbool = m == 194 | m == 195;
if any(m == 192)
    values = {};
    return
end
if any(isbool)
    if all(isbool)
        values = m == 195;
    else
        values = {};
    end
    return
end
isfloat = m == 202 | m == 203;
if all(m == 202)
    values = payload(b, starts, 5, 'single');
    return
end
if any(isfloat)
    values = zeros(1, len);
else
    values = zeros(1, len, 'int64');
end
big = [];
for f = unique(m)
    idx = m == f;
    switch double(f)
        case 202
            v = double(payload(b, starts(idx), 5, 'single'));
        case 203
            v = payload(b, starts(idx), 9, 'double');
        case 204
            v = int64(b(starts(idx) + 1));
        case 205
            v = int64(payload(b, starts(idx), 3, 'uint16'));
        case 206
            v = int64(payload(b, starts(idx), 5, 'uint32'));
        case 207
            u = payload(b, starts(idx), 9, 'uint64');
            if any(bitshift(u, -63) ~= 0)
                big = idx;
                bigvalues = u;
                continue
            end
            v = int64(u);
        case 208
            v = int64(payload(b, starts(idx), 2, 'int8'));
        case 209
            v = int64(payload(b, starts(idx), 3, 'int16'));
        case 210
            v = int64(payload(b, starts(idx), 5, 'int32'));
        case 211
            v = payload(b, starts(idx), 9, 'int64');
        otherwise
            % fixints: 0-127 and 224-255 (-32 to -1)
            x = double(f);
            v = int64(x - 256 * (x >= 224));
    end
    if isa(values, 'double')
        values(idx) = double(v);
    else
        values(idx) = v;
    end
end
if ~isempty(big)
    if isa(values, 'double')
        values(big) = double(bigvalues);
    elseif any(values(~big) < 0)
        values = {};
    else
        u = uint64(values);
        u(big) = bigvalues;
        values = u;
    end
end
end

function v = payload(b, starts, size, cls)
% The big-endian payloads after the first byte of each element, converted at once
k = size - 1;
if k == 1
    v = typecast(b(starts + 1), cls);
    return
end
idx = bsxfun(@plus, starts(:), 1:k)';
v = swapbytes(typecast(reshape(b(idx), 1, []), cls));
end

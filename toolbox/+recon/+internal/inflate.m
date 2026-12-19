function [out, next] = inflate(bytes, start)
%INFLATE  Decodes raw DEFLATE data (RFC 1951) in M-code.
%   [OUT, NEXT] = recon.internal.inflate(BYTES, START) decodes the DEFLATE stream starting at
%   byte START of the uint8 vector BYTES. OUT is a uint8 row of the decoded bytes, NEXT the
%   index of the first byte after the stream. Raises recon:data:corrupt on invalid data. Not
%   public API: the fallback of recon.internal.gunzip_blocks when the platform's gunzip fails.
%
%   The Huffman tables are built at once; the decode loop is sequential but reads each code
%   with one lookup: a 15-bit window value is precomputed (by conv) for every bit position of
%   the next 64 KiB of input, and indexes a 32768-entry table of symbols and code lengths.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

persistent fixed
if isempty(fixed)
    [fixed.ls, fixed.ll] = table_of([8 * ones(1, 144), 9 * ones(1, 112), 7 * ones(1, 24), ...
        8 * ones(1, 8)]);
    [fixed.ds, fixed.dl] = table_of(5 * ones(1, 32));
end
LBASE = [3 4 5 6 7 8 9 10 11 13 15 17 19 23 27 31 35 43 51 59 67 83 99 115 131 163 195 227 258];
LEXT = [0 0 0 0 0 0 0 0 1 1 1 1 2 2 2 2 3 3 3 3 4 4 4 4 5 5 5 5 0];
DBASE = [1 2 3 4 5 7 9 13 17 25 33 49 65 97 129 193 257 385 513 769 1025 1537 2049 3073 ...
    4097 6145 8193 12289 16385 24577];
DEXT = [0 0 0 0 1 1 2 2 3 3 4 4 5 5 6 6 7 7 8 8 9 9 10 10 11 11 12 12 13 13];
P2 = 2 .^ (0:15);
CHUNK = 65536;      % input bytes per window
bytes = reshape(bytes(start:end), 1, []);
nb = numel(bytes);
cap = max(1024, 4 * nb);
out = zeros(1, cap, 'uint8');
o = 1;              % next output index
p = 0;              % bit position in BYTES (0-based)
wbase = 0;          % bit position of win(1)
win = [];
final = false;
while ~final
    [win, wbase] = refill(bytes, p, win, wbase, CHUNK);
    v = win(p - wbase + 1);
    final = mod(v, 2) == 1;
    type = mod(floor(v / 2), 4);
    p = p + 3;
    if type == 0
        % Stored: LEN and NLEN, then LEN bytes as they are
        q = ceil(p / 8);
        if q + 4 > nb
            corrupt('a stored block runs past the end');
        end
        len = double(bytes(q + 1)) + 256 * double(bytes(q + 2));
        if double(bytes(q + 3)) + 256 * double(bytes(q + 4)) ~= 65535 - len
            corrupt('a stored block''s length check fails');
        end
        if q + 4 + len > nb
            corrupt('a stored block runs past the end');
        end
        if o + len > cap
            cap = 2 * cap + len;
            out(cap) = 0;
        end
        out(o:o + len - 1) = bytes(q + 5:q + 4 + len);
        o = o + len;
        p = 8 * (q + 4 + len);
        continue
    elseif type == 1
        ls = fixed.ls;
        ll = fixed.ll;
        ds = fixed.ds;
        dl = fixed.dl;
    elseif type == 2
        [ls, ll, ds, dl, p, win, wbase] = dynamic(bytes, p, win, wbase, CHUNK);
    else
        corrupt('a block has the reserved type 3');
    end
    limit = numel(win) - 48;
    while true
        if p - wbase > limit
            [win, wbase] = refill(bytes, p, win, wbase, CHUNK);
            limit = numel(win) - 48;
        end
        v = win(p - wbase + 1) + 1;
        sym = ls(v);
        p = p + ll(v);
        if sym < 256
            if sym < 0
                corrupt('an invalid literal/length code');
            end
            out(o) = sym;
            o = o + 1;
            if o > cap
                cap = 2 * cap;
                out(cap) = 0;
            end
        elseif sym == 256
            break
        else
            sym = sym - 256;
            if sym > 29
                corrupt('an invalid length code');
            end
            len = LBASE(sym);
            n = LEXT(sym);
            if n > 0
                len = len + mod(win(p - wbase + 1), P2(n + 1));
                p = p + n;
            end
            v = win(p - wbase + 1) + 1;
            d = ds(v);
            p = p + dl(v);
            if d < 0 || d > 29
                corrupt('an invalid distance code');
            end
            n = DEXT(d + 1);
            d = DBASE(d + 1);
            if n > 0
                d = d + mod(win(p - wbase + 1), P2(n + 1));
                p = p + n;
            end
            if d >= o
                corrupt('a distance reaches before the start of the output');
            end
            if o + len > cap
                cap = 2 * cap + len;
                out(cap) = 0;
            end
            % Always through an index vector (mod makes one): a range would give Octave a
            % slice sharing OUT's memory, and the assignment would then copy all of OUT
            out(o:o + len - 1) = out(o - d + mod(0:len - 1, d));
            o = o + len;
        end
    end
    if p > 8 * nb
        corrupt('the data ends inside a block');
    end
end
out = out(1:o - 1);
next = start + ceil(p / 8);
end

function [win, wbase] = refill(bytes, p, win, wbase, chunk)
% The 15-bit values starting at every bit of the CHUNK bytes from bit P's byte
if ~isempty(win) && p - wbase + 48 <= numel(win)
    return
end
q = floor(p / 8);
if q >= numel(bytes)
    corrupt('the data ends inside a block');
end
last = min(q + chunk, numel(bytes));
b = double(bytes(q + 1:last));
if last == numel(bytes)
    b = [b, zeros(1, 8)];   % past the end of the data: zeros, caught by the callers
end
bits = reshape(mod(floor(b ./ [1; 2; 4; 8; 16; 32; 64; 128]), 2), 1, []);
% Only windows lying wholly in these bytes: the next ones come with the next chunk
win = conv(bits, 2 .^ (14:-1:0), 'valid');
wbase = 8 * q;
end

function [ls, ll, ds, dl, p, win, wbase] = dynamic(bytes, p, win, wbase, chunk)
% A dynamic block's code tables (RFC 1951 3.2.7)
ORDER = [16 17 18 0 8 7 9 6 10 5 11 4 12 3 13 2 14 1 15];
[win, wbase] = refill(bytes, p, win, wbase, chunk);
v = win(p - wbase + 1);
hlit = mod(v, 32) + 257;
hdist = mod(floor(v / 32), 32) + 1;
hclen = mod(floor(v / 1024), 16) + 4;
p = p + 14;
lengths = zeros(1, 19);
for k = 1:hclen
    [win, wbase] = refill(bytes, p, win, wbase, chunk);
    lengths(ORDER(k) + 1) = mod(win(p - wbase + 1), 8);
    p = p + 3;
end
[cs, cl] = table_of(lengths);
n = hlit + hdist;
lengths = zeros(1, n);
k = 1;
while k <= n
    [win, wbase] = refill(bytes, p, win, wbase, chunk);
    v = win(p - wbase + 1) + 1;
    sym = cs(v);
    p = p + cl(v);
    if sym < 0
        corrupt('an invalid code length code');
    elseif sym < 16
        lengths(k) = sym;
        k = k + 1;
        continue
    end
    v = win(p - wbase + 1);
    if sym == 16
        if k == 1
            corrupt('a repeat with no previous length');
        end
        r = 3 + mod(v, 4);
        p = p + 2;
        value = lengths(k - 1);
    elseif sym == 17
        r = 3 + mod(v, 8);
        p = p + 3;
        value = 0;
    else
        r = 11 + mod(v, 128);
        p = p + 7;
        value = 0;
    end
    if k + r - 1 > n
        corrupt('code lengths run past their count');
    end
    lengths(k:k + r - 1) = value;
    k = k + r;
end
if lengths(257) == 0
    corrupt('no end-of-block code');
end
[ls, ll] = table_of(lengths(1:hlit));
[ds, dl] = table_of(lengths(hlit + 1:end));
end

function [sym, len] = table_of(lengths)
% Lookup tables of a canonical Huffman code: for every 15-bit window value (bits in stream
% order, the first in the lowest bit), the symbol (-1: no code) and the code's length
sym = -ones(1, 32768);
len = zeros(1, 32768);
used = find(lengths > 0);
if isempty(used)
    return
end
L = lengths(used);
counts = accumarray(L(:), 1, [15 1]).';
code = 0;
first = zeros(1, 15);
for bits = 1:15
    if bits > 1
        code = (code + counts(bits - 1)) * 2;
    end
    first(bits) = code;
    if code + counts(bits) > 2 ^ bits
        corrupt('an over-subscribed Huffman code');
    end
end
% Symbols in order of (length, symbol) take consecutive codes from their length's first
[~, order] = sortrows([L(:), used(:)]);
L = L(order);
used = used(order);
starts = cumsum([0, counts(1:14)]);
codes = first(L) + (1:numel(L)) - 1 - starts(L);
% Codes are read most significant bit first: reverse them into window order
rev = zeros(size(codes));
c = codes;
for bit = 1:max(L)
    m = bit <= L;
    rev(m) = rev(m) * 2 + mod(c(m), 2);
    c(m) = floor(c(m) / 2);
end
for bits = unique(L)
    m = L == bits;
    idx = rev(m).' + (0:2 ^ (15 - bits) - 1) * 2 ^ bits + 1;
    sym(idx) = repmat(used(m).' - 1, 1, size(idx, 2));
    len(idx) = bits;
end
end

function corrupt(what)
error('recon:data:corrupt', 'A gzip block is corrupt: %s', what);
end

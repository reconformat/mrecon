function bytes = encode(value)
%ENCODE  Encodes a MATLAB value as msgpack.
%   BYTES = recon.msgpack.encode(VALUE) returns a uint8 row vector. Values are written as:
%     [] (0x0 double)            nil
%     logical scalar             boolean
%     double / single scalar     float 64 / float 32 (never narrowed or written as an integer)
%     integer scalar (int8-int64, uint16-uint64)   the smallest msgpack integer that holds it
%     uint8 array (any size)     bin: uint8 is binary data, as recon.msgpack.unpack returns it
%     char row vector or string  str, as UTF-8
%     numeric or logical vector  array of the above (other empty vectors: an empty array)
%     cell vector                array, each element encoded
%     string array               array of str
%     struct scalar              map from field names, in field order
%     struct array               array of maps
%     recon.msgpack.Map          map, in its order
%     containers.Map             map, in its (sorted) key order
%   Matrices, complex numbers and other types are refused (recon:msgpack:unsupported). Integer
%   vectors are written as fixints when every element fits in one, else as int 64 (or uint 64).
%
%   See also recon.msgpack.decode, recon.msgpack.Map.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

bytes = enc(value);
end

function b = enc(v)
if isa(v, 'double') && size(v, 1) == 0 && size(v, 2) == 0 && ndims(v) == 2
    b = uint8(192);
elseif ischar(v)
    if ~isempty(v) && size(v, 1) ~= 1
        unsupported(v, 'a char matrix');
    end
    b = str(v);
elseif isa(v, 'string')
    if isscalar(v)
        b = str(char(v));
    else
        parts = cell(1, numel(v));
        for k = 1:numel(v)
            parts{k} = str(char(v(k)));
        end
        b = [arrhdr(numel(v)), parts{:}];
    end
elseif islogical(v)
    if isscalar(v)
        b = uint8(194 + v);
    else
        vec(v);
        b = [arrhdr(numel(v)), uint8(194 + reshape(v, 1, []))];
    end
elseif isa(v, 'uint8')
    b = [binhdr(numel(v)), reshape(v, 1, [])];
elseif isnumeric(v)
    if ~isreal(v)
        unsupported(v, 'a complex number');
    end
    if isscalar(v)
        if isa(v, 'double')
            b = [uint8(203), be(v)];
        elseif isa(v, 'single')
            b = [uint8(202), be(v)];
        else
            b = int(v);
        end
    else
        vec(v);
        b = [arrhdr(numel(v)), numbers(reshape(v, 1, []))];
    end
elseif iscell(v)
    vec(v);
    parts = cell(1, numel(v));
    for k = 1:numel(v)
        parts{k} = enc(v{k});
    end
    b = [arrhdr(numel(v)), parts{:}];
elseif isstruct(v)
    if isscalar(v)
        % (not "values": that name would hide values() for containers.Map below)
        names = fieldnames(v);
        fields = cell(1, numel(names));
        for k = 1:numel(names)
            fields{k} = v.(names{k});
        end
        b = map(names, fields);
    else
        vec(v);
        parts = cell(1, numel(v));
        for k = 1:numel(v)
            parts{k} = enc(v(k));
        end
        b = [arrhdr(numel(v)), parts{:}];
    end
elseif isa(v, 'recon.msgpack.Map')
    b = map(v.Keys, v.Values);
elseif isa(v, 'containers.Map')
    b = map(keys(v), values(v));
else
    unsupported(v, sprintf('a %s', class(v)));
end
end

function vec(v)
if ~isempty(v) && ~isvector(v)
    unsupported(v, 'a matrix');
end
end

function unsupported(~, what)
error('recon:msgpack:unsupported', 'Cannot write %s as msgpack', what);
end

function b = be(x)
% Big-endian bytes of each element, as one row
if isscalar(x)
    b = typecast(x, 'uint8');
    b = b(end:-1:1);   % little-endian, as every MATLAB and Octave platform is (swapbytes
                       % is an M-file in Octave: slow for one value)
else
    b = typecast(swapbytes(reshape(x, 1, [])), 'uint8');
end
end

function b = str(s)
if isempty(s)
    data = uint8([]);
elseif all(double(s) < 128)   % (s < 128 on chars sets lastwarn in Octave)
    data = uint8(s);
elseif recon.internal.is_octave()
    data = uint8(s); % Octave characters are UTF-8 bytes already
else
    data = unicode2native(s, 'UTF-8');
end
data = reshape(data, 1, []);
n = numel(data);
if n < 32
    h = uint8(160 + n);
elseif n < 256
    h = uint8([217 n]);
elseif n < 65536
    h = [uint8(218), be(uint16(n))];
else
    h = [uint8(219), be(uint32(n))];
end
b = [h, data];
end

function h = arrhdr(n)
if n < 16
    h = uint8(144 + n);
elseif n < 65536
    h = [uint8(220), be(uint16(n))];
else
    h = [uint8(221), be(uint32(n))];
end
end

function h = maphdr(n)
if n < 16
    h = uint8(128 + n);
elseif n < 65536
    h = [uint8(222), be(uint16(n))];
else
    h = [uint8(223), be(uint32(n))];
end
end

function h = binhdr(n)
if n < 256
    h = uint8([196 n]);
elseif n < 65536
    h = [uint8(197), be(uint16(n))];
else
    h = [uint8(198), be(uint32(n))];
end
end

function b = map(ks, vs)
n = numel(ks);
parts = cell(1, 2 * n);
for k = 1:n
    parts{2 * k - 1} = enc(ks{k});
    parts{2 * k} = enc(vs{k});
end
b = [maphdr(n), parts{:}];
end

function b = int(x)
% The smallest msgpack integer holding the integer scalar X
if isa(x, 'uint64') && bitshift(x, -63) ~= 0
    b = [uint8(207), be(x)];
    return
end
x = int64(x);
if x >= 0
    if x < 128
        b = uint8(x);
    elseif x < 256
        b = uint8([204 x]);
    elseif x < 65536
        b = [uint8(205), be(uint16(x))];
    elseif x < 4294967296
        b = [uint8(206), be(uint32(x))];
    else
        b = [uint8(207), be(uint64(x))];
    end
elseif x >= -32
    b = typecast(int8(x), 'uint8');
elseif x >= -128
    b = [uint8(208), typecast(int8(x), 'uint8')];
elseif x >= -32768
    b = [uint8(209), be(int16(x))];
elseif x >= -2147483648
    b = [uint8(210), be(int32(x))];
else
    b = [uint8(211), be(x)];
end
end

function b = numbers(x)
% An array's elements, all of X's class, written at once
n = numel(x);
if n == 0
    b = uint8([]);
    return
end
if isa(x, 'double')
    marker = 203;
    w = 8;
    data = be(x);
elseif isa(x, 'single')
    marker = 202;
    w = 4;
    data = be(x);
elseif isa(x, 'uint64') && any(bitshift(x, -63) ~= 0)
    marker = 207;
    w = 8;
    data = be(x);
else
    x = int64(x);
    if all(x >= -32 & x <= 127)
        b = typecast(int8(x), 'uint8');
        return
    end
    marker = 211;
    w = 8;
    data = be(x);
end
b = reshape([repmat(uint8(marker), 1, n); reshape(data, w, n)], 1, []);
end

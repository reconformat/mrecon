% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_msgpack_column()
tests = {@float64s, @float32s, @mixed_floats, @integers_of_every_width, @big_unsigned, ...
    @booleans, @not_numbers, @empty_and_headers, @matches_unpack, @large_column, ...
    @truncated_columns, @not_an_array};
end

function float64s()
x = [0, 1.5, -2.25, pi, 1e300, -0, Inf];
[v, p] = recon.msgpack.unpack_column(encode_each(x, 'double'));
expect_same(v, x);
expect_same(p, 2 + 9 * numel(x));
end

function float32s()
x = single([0.5, -1, 3.25]);
expect_same(recon.msgpack.unpack_column(encode_each(x, 'single')), x);
end

function mixed_floats()
% float 32 and float 64 may be mixed in one column (CLARIFICATIONS.md 2.2.1): doubles
b = [hex('93'), hex('ca 3f c0 00 00'), hex('cb 40 04 00 00 00 00 00 00'), hex('ca bf 80 00 00')];
expect_same(recon.msgpack.unpack_column(b), [1.5, 2.5, -1]);
% integers among floats become doubles too
b = [hex('93'), hex('cb 3f f8 00 00 00 00 00 00'), hex('05'), hex('d0 fe')];
expect_same(recon.msgpack.unpack_column(b), [1.5, 5, -2]);
end

function integers_of_every_width()
% Compact writers use the smallest format for each value, so one column mixes them
b = [hex('9d'), hex('00 7f ff e0'), hex('cc ff'), hex('cd ff ff'), hex('ce ff ff ff ff'), ...
    hex('cf 7f ff ff ff ff ff ff ff'), hex('d0 80'), hex('d1 80 00'), hex('d2 80 00 00 00'), ...
    hex('d3 80 00 00 00 00 00 00 00'), hex('d3 00 00 00 00 00 00 00 07')];
expect_same(recon.msgpack.unpack_column(b), [int64([0 127 -1 -32 255 65535 4294967295]), ...
    intmax('int64'), int64([-128 -32768 -2147483648]), intmin('int64'), int64(7)]);
% One format throughout (the fast path)
expect_same(recon.msgpack.unpack_column([hex('93'), hex('d3 00 00 00 00 00 00 00 01'), ...
    hex('d3 ff ff ff ff ff ff ff ff'), hex('d3 00 00 00 01 00 00 00 00')]), int64([1 -1 4294967296]));
expect_same(recon.msgpack.unpack_column([hex('92'), hex('cd 01 00 cd 02 00')]), int64([256 512]));
expect_same(recon.msgpack.unpack_column(hex('93 01 02 03')), int64([1 2 3]));
end

function big_unsigned()
top = hex('cf ff ff ff ff ff ff ff ff');
expect_same(recon.msgpack.unpack_column([hex('92'), top, hex('05')]), [intmax('uint64'), uint64(5)]);
% with a negative integer, neither int64 nor uint64 holds them all: a cell
expect_same(recon.msgpack.unpack_column([hex('92'), top, hex('ff')]), {intmax('uint64'), int64(-1)});
% with a float, doubles
expect_same(recon.msgpack.unpack_column([hex('92'), top, hex('cb 3f f8 00 00 00 00 00 00')]), ...
    [double(intmax('uint64')), 1.5]);
end

function booleans()
expect_same(recon.msgpack.unpack_column(hex('94 c3 c2 c2 c3')), [true false false true]);
% booleans are not numbers (8.2.3): mixed with numbers they stay values
expect_same(recon.msgpack.unpack_column(hex('92 c3 01')), {true, int64(1)});
end

function not_numbers()
expect_same(recon.msgpack.unpack_column(hex('93 01 c0 02')), {int64(1), [], int64(2)});
expect_same(recon.msgpack.unpack_column(hex('92 a1 61 a1 62')), {'a', 'b'});
expect_same(recon.msgpack.unpack_column(hex('92 01 91 02')), {int64(1), {int64(2)}});
expect_same(recon.msgpack.unpack_column(hex('92 c0 c0')), {[], []});
end

function empty_and_headers()
[v, p] = recon.msgpack.unpack_column(hex('90'));
expect_same(v, cell(1, 0));
expect_same(p, 2);
n = 70000;
x = (1:n) / 7;
b = encode_each(x, 'double');
expect_same(b(1), uint8(221));
expect_same(recon.msgpack.unpack_column(b), x);
x = 1:20;
b = encode_each(x, 'double');
expect_same(b(1), uint8(220));
expect_same(recon.msgpack.unpack_column(b), x);
end

function matches_unpack()
% At a position inside other data, as a meld block is read
b = [hex('a1 78'), encode_each([1 2 3], 'double'), hex('c3')];
[v, p] = recon.msgpack.unpack_column(b, 3);
expect_same(v, [1 2 3]);
expect_same(recon.msgpack.unpack(b, p), true);
end

function large_column()
% A million float 64s decode without a loop over them
x = linspace(-1, 1, 1e6);
b = encode_each(x, 'double');
started = tic;
v = recon.msgpack.unpack_column(b);
elapsed = toc(started);
expect_same(v, x);
expect_true(elapsed < 5, 'a million float 64s took %.1f s', elapsed);
% and a million integers in mixed formats with one simple loop
y = int64(mod(0:999999, 280)) - 24; % -24 to 255: fixints and uint 8s
small = y >= -32 & y <= 127;
bytes = [typecast(int8(max(min(y, 127), -128)), 'uint8'); uint8(max(y, 0))];
bytes(1, ~small) = 204;
keep = [true(1, numel(y)); ~small];
b = [hex('dd 00 0f 42 40'), reshape(bytes(keep), 1, [])];
started = tic;
v = recon.msgpack.unpack_column(b);
elapsed = toc(started);
expect_same(v, y);
expect_true(elapsed < 30, 'a million mixed integers took %.1f s', elapsed);
end

function truncated_columns()
whole = [hex('93'), hex('cb 3f f8 00 00 00 00 00 00'), hex('cd 01 00'), hex('05')];
recon.msgpack.unpack_column(whole);
for n = 0:numel(whole) - 1
    expect_error(@() recon.msgpack.unpack_column(whole(1:n)), 'recon:msgpack:truncated');
end
uniform = encode_each([1 2 3], 'double');
for n = 0:numel(uniform) - 1
    expect_error(@() recon.msgpack.unpack_column(uniform(1:n)), 'recon:msgpack:truncated');
end
expect_error(@() recon.msgpack.unpack_column(hex('dd ff ff ff ff 01')), 'recon:msgpack:truncated');
end

function not_an_array()
expect_error(@() recon.msgpack.unpack_column(hex('81 a1 61 01')), 'recon:msgpack:notArray');
expect_error(@() recon.msgpack.unpack_column(hex('01')), 'recon:msgpack:notArray');
end

function b = encode_each(x, cls)
% An array of X, each element written in CLS's float format
n = numel(x);
if n < 16
    h = uint8(144 + n);
elseif n < 65536
    h = [uint8(220), typecast(swapbytes(uint16(n)), 'uint8')];
else
    h = [uint8(221), typecast(swapbytes(uint32(n)), 'uint8')];
end
if strcmp(cls, 'double')
    m = 203;
    w = 8;
else
    m = 202;
    w = 4;
end
data = reshape(typecast(swapbytes(cast(x, cls)), 'uint8'), w, n);
b = [h, reshape([repmat(uint8(m), 1, n); data], 1, [])];
end

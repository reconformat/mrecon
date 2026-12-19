% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_msgpack_encode()
tests = {@scalars, @smallest_integers, @floats_never_narrowed, @strings, @string_headers, ...
    @non_ascii, @binary, @vectors, @array_headers, @cells, @structs, @maps, @round_trips, ...
    @refused};
end

function scalars()
expect_same(recon.msgpack.encode([]), hex('c0'));
expect_same(recon.msgpack.encode(false), hex('c2'));
expect_same(recon.msgpack.encode(true), hex('c3'));
expect_same(recon.msgpack.encode(1.5), hex('cb 3f f8 00 00 00 00 00 00'));
expect_same(recon.msgpack.encode(single(1.5)), hex('ca 3f c0 00 00'));
end

function smallest_integers()
cases = {
    int64(0), '00'
    int64(127), '7f'
    int64(128), 'cc 80'
    int64(255), 'cc ff'
    int64(256), 'cd 01 00'
    int64(65535), 'cd ff ff'
    int64(65536), 'ce 00 01 00 00'
    int64(4294967295), 'ce ff ff ff ff'
    int64(4294967296), 'cf 00 00 00 01 00 00 00 00'
    int64(-1), 'ff'
    int64(-32), 'e0'
    int64(-33), 'd0 df'
    int64(-128), 'd0 80'
    int64(-129), 'd1 ff 7f'
    int64(-32768), 'd1 80 00'
    int64(-32769), 'd2 ff ff 7f ff'
    int64(-2147483648), 'd2 80 00 00 00'
    int64(-2147483649), 'd3 ff ff ff ff 7f ff ff ff'
    intmin('int64'), 'd3 80 00 00 00 00 00 00 00'
    intmax('int64'), 'cf 7f ff ff ff ff ff ff ff'
    intmax('uint64'), 'cf ff ff ff ff ff ff ff ff'
    int8(-5), 'fb'
    uint16(300), 'cd 01 2c'
    int32(-70000), 'd2 ff fe ee 90'
    uint32(5), '05'
    };
for k = 1:size(cases, 1)
    expect_same(recon.msgpack.encode(cases{k, 1}), hex(cases{k, 2}), cases{k, 2});
end
end

function floats_never_narrowed()
% A double is float 64 even when it is whole or fits a float 32 (CLARIFICATIONS.md 2.2.2)
expect_same(recon.msgpack.encode(2), hex('cb 40 00 00 00 00 00 00 00'));
expect_same(recon.msgpack.encode(0.5), hex('cb 3f e0 00 00 00 00 00 00'));
end

function strings()
expect_same(recon.msgpack.encode(''), hex('a0'));
expect_same(recon.msgpack.encode('abc'), hex('a3 61 62 63'));
expect_same(recon.msgpack.encode(char(zeros(1, 0))), hex('a0'));
expect_same(recon.msgpack.encode("abc"), hex('a3 61 62 63'));
end

function string_headers()
for n = [31 32 255 256 65535 65536]
    b = recon.msgpack.encode(repmat('y', 1, n));
    if n < 32
        h = uint8(160 + n);
    elseif n < 256
        h = uint8([217 n]);
    elseif n < 65536
        h = [uint8(218), typecast(swapbytes(uint16(n)), 'uint8')];
    else
        h = [uint8(219), typecast(swapbytes(uint32(n)), 'uint8')];
    end
    expect_same(b(1:numel(h)), h, sprintf('header of %d', n));
    expect_same(numel(b), numel(h) + n);
end
end

function non_ascii()
utf8 = uint8([99 97 102 195 169 32 226 130 172 32 240 159 152 128]);
s = recon.msgpack.decode([uint8(160 + numel(utf8)), utf8]);
expect_same(recon.msgpack.encode(s), [uint8(160 + numel(utf8)), utf8]);
end

function binary()
expect_same(recon.msgpack.encode(uint8([1 2 3])), hex('c4 03 01 02 03'));
expect_same(recon.msgpack.encode(uint8([1; 2])), hex('c4 02 01 02'));
expect_same(recon.msgpack.encode(zeros(1, 0, 'uint8')), hex('c4 00'));
data = uint8(mod(0:65535, 256));
b = recon.msgpack.encode(data);
expect_same(b(1:5), hex('c6 00 01 00 00'));
expect_same(recon.msgpack.decode(b), data);
end

function vectors()
expect_same(recon.msgpack.encode([1.5 2]), hex('92 cb 3f f8 00 00 00 00 00 00 cb 40 00 00 00 00 00 00 00'));
expect_same(recon.msgpack.encode([1.5; 2]), hex('92 cb 3f f8 00 00 00 00 00 00 cb 40 00 00 00 00 00 00 00'));
expect_same(recon.msgpack.encode(single([1.5 -1])), hex('92 ca 3f c0 00 00 ca bf 80 00 00'));
expect_same(recon.msgpack.encode([true false]), hex('92 c3 c2'));
expect_same(recon.msgpack.encode(int64([1 -2 127])), hex('93 01 fe 7f'));
expect_same(recon.msgpack.encode(int16([1 200])), hex('92 d3 00 00 00 00 00 00 00 01 d3 00 00 00 00 00 00 00 c8'));
expect_same(recon.msgpack.encode([intmax('uint64') 1]), ...
    hex('92 cf ff ff ff ff ff ff ff ff cf 00 00 00 00 00 00 00 01'));
expect_same(recon.msgpack.encode(zeros(1, 0)), hex('90'));
expect_same(recon.msgpack.encode(zeros(0, 1)), hex('90'));
expect_same(recon.msgpack.encode(false(1, 0)), hex('90'));
end

function array_headers()
for n = [15 16 65535 65536]
    b = recon.msgpack.encode(true(1, n));
    if n < 16
        h = uint8(144 + n);
    elseif n < 65536
        h = [uint8(220), typecast(swapbytes(uint16(n)), 'uint8')];
    else
        h = [uint8(221), typecast(swapbytes(uint32(n)), 'uint8')];
    end
    expect_same(b(1:numel(h)), h, sprintf('header of %d', n));
end
end

function cells()
expect_same(recon.msgpack.encode({}), hex('90'));
expect_same(recon.msgpack.encode({1.5}), hex('91 cb 3f f8 00 00 00 00 00 00'));
expect_same(recon.msgpack.encode({int64(1), 'x', [], {true}}), hex('94 01 a1 78 c0 91 c3'));
if ~exist('OCTAVE_VERSION', 'builtin')
    % a string array (in Octave, double quotes make a char vector)
    expect_same(recon.msgpack.encode(["a" "bc"]), hex('92 a1 61 a2 62 63'));
end
end

function structs()
s = struct('b', int64(1), 'a', 'x');
expect_same(recon.msgpack.encode(s), hex('82 a1 62 01 a1 61 a1 78'));
expect_same(recon.msgpack.encode(struct()), hex('80'));
t = struct('k', {int64(1), int64(2)});
expect_same(recon.msgpack.encode(t), hex('92 81 a1 6b 01 81 a1 6b 02'));
end

function maps()
m = recon.msgpack.Map({'z', 'a', ''}, {int64(1), int64(2), []});
expect_same(recon.msgpack.encode(m), hex('83 a1 7a 01 a1 61 02 a0 c0'));
m = recon.msgpack.Map({int64(1), true}, {'a', 'b'});
expect_same(recon.msgpack.encode(m), hex('82 01 a1 61 c3 a1 62'));
c = containers.Map({'b', 'a'}, {int64(1), int64(2)});
expect_same(recon.msgpack.encode(c), hex('82 a1 61 02 a1 62 01'));
expect_same(recon.msgpack.encode(recon.msgpack.Map()), hex('80'));
end

function round_trips()
values = {[], true, int64(-5), intmin('int64'), intmax('uint64'), 2.5, single(-0.25), 'name', ...
    uint8([0 255]), {int64(1), 'two', {3.5}}, cell(1, 0), ...
    recon.msgpack.Map({'tabs', 'objs'}, {recon.msgpack.Map({'T'}, {recon.msgpack.Map( ...
    {'sigs', 'als'}, {{'x', 'y'}, recon.msgpack.Map()})}), recon.msgpack.Map()})};
for k = 1:numel(values)
    expect_same(recon.msgpack.decode(recon.msgpack.encode(values{k})), values{k}, sprintf('value %d', k));
end
end

function refused()
expect_error(@() recon.msgpack.encode(ones(2, 2)), 'recon:msgpack:unsupported');
expect_error(@() recon.msgpack.encode(['ab'; 'cd']), 'recon:msgpack:unsupported');
expect_error(@() recon.msgpack.encode(1 + 2i), 'recon:msgpack:unsupported');
expect_error(@() recon.msgpack.encode(@sin), 'recon:msgpack:unsupported');
expect_error(@() recon.msgpack.encode({1, 2; 3, 4}), 'recon:msgpack:unsupported');
end

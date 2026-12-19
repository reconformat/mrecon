% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_msgpack_decode()
tests = {@nil_and_booleans, @integers, @integer_extremes, @floats, @strings, ...
    @string_formats, @invalid_utf8, @binary, @arrays, @maps, @repeated_keys, @other_keys, ...
    @map_lookups, @nested, @position, @truncated_everywhere, @impossible_lengths, ...
    @ext_refused, @c1_refused, @trailing_bytes, @needs_uint8};
end

function nil_and_booleans()
expect_same(recon.msgpack.decode(hex('c0')), []);
expect_same(recon.msgpack.decode(hex('c2')), false);
expect_same(recon.msgpack.decode(hex('c3')), true);
end

function integers()
cases = {
    '00', 0
    '7f', 127
    'ff', -1
    'e0', -32
    'cc 80', 128
    'cc ff', 255
    'cd 01 00', 256
    'cd ff ff', 65535
    'ce 00 01 00 00', 65536
    'ce ff ff ff ff', 4294967295
    'cf 00 00 00 01 00 00 00 00', 4294967296
    'd0 df', -33
    'd0 80', -128
    'd1 ff 7f', -129
    'd1 80 00', -32768
    'd2 ff ff 7f ff', -32769
    'd2 80 00 00 00', -2147483648
    'd3 ff ff ff ff 7f ff ff ff', -2147483649
    'cc 05', 5
    'd3 00 00 00 00 00 00 00 05', 5
    };
for k = 1:size(cases, 1)
    expect_same(recon.msgpack.decode(hex(cases{k, 1})), int64(cases{k, 2}), cases{k, 1});
end
end

function integer_extremes()
% The full signed and unsigned 64-bit ranges, exactly (CLARIFICATIONS.md 2.2.3)
expect_same(recon.msgpack.decode(hex('d3 80 00 00 00 00 00 00 00')), intmin('int64'));
expect_same(recon.msgpack.decode(hex('d3 7f ff ff ff ff ff ff ff')), intmax('int64'));
expect_same(recon.msgpack.decode(hex('cf 7f ff ff ff ff ff ff ff')), intmax('int64'));
expect_same(recon.msgpack.decode(hex('cf 80 00 00 00 00 00 00 00')), bitshift(uint64(1), 63));
expect_same(recon.msgpack.decode(hex('cf ff ff ff ff ff ff ff ff')), intmax('uint64'));
expect_same(recon.msgpack.decode(hex('cf 00 20 00 00 00 00 00 01')), int64(9007199254740993));
end

function floats()
expect_same(recon.msgpack.decode(hex('cb 3f f8 00 00 00 00 00 00')), 1.5);
expect_same(recon.msgpack.decode(hex('cb c0 09 21 fb 54 44 2d 18')), -pi);
expect_same(recon.msgpack.decode(hex('ca 3f c0 00 00')), single(1.5));
expect_same(recon.msgpack.decode(hex('ca 3d cc cc cd')), single(0.1));
expect_same(recon.msgpack.decode(hex('cb 7f f0 00 00 00 00 00 00')), Inf);
expect_same(recon.msgpack.decode(hex('cb ff f0 00 00 00 00 00 00')), -Inf);
expect_true(isnan(recon.msgpack.decode(hex('cb 7f f8 00 00 00 00 00 00'))));
expect_same(recon.msgpack.decode(hex('cb 80 00 00 00 00 00 00 00')), -0);
end

function strings()
expect_same(recon.msgpack.decode(hex('a0')), '');
expect_same(recon.msgpack.decode(hex('a3 61 62 63')), 'abc');
% U+00E9 and U+20AC
expect_same(recon.msgpack.decode(hex('a5 c3 a9 e2 82 ac')), from_utf8([195 169 226 130 172]));
% U+1F600, four bytes in UTF-8, a surrogate pair in MATLAB
expect_same(recon.msgpack.decode(hex('a4 f0 9f 98 80')), from_utf8([240 159 152 128]));
end

function string_formats()
% Every str format (2.1.2), including str 8 (2.1.3)
for n = [0 31 32 255 256 65535 65536]
    s = repmat('x', 1, n);
    if n == 0
        s = ''; % the canonical empty string
    end
    if n < 32
        h = uint8(160 + n);
    elseif n < 256
        h = uint8([217 n]);
    elseif n < 65536
        h = [uint8(218), typecast(swapbytes(uint16(n)), 'uint8')];
    else
        h = [uint8(219), typecast(swapbytes(uint32(n)), 'uint8')];
    end
    expect_same(recon.msgpack.decode([h, uint8(s)]), s, sprintf('str of %d', n));
    if n < 256
        expect_same(recon.msgpack.decode([uint8([217 n]), uint8(s)]), s, sprintf('str 8 of %d', n));
    end
end
end

function invalid_utf8()
% Each maximal invalid part becomes one U+FFFD, as Python's "replace" (2.1.4)
r = from_utf8([239 191 189]);
cases = {
    [97 255 98], ['a' r 'b']                      % a byte that never starts UTF-8
    [97 240 159 65], ['a' r 'A']                  % a cut-short four-byte sequence: one U+FFFD
    [237 160 128], [r r r]                        % a surrogate: three
    [192 175], [r r]                              % an overlong lead byte
    [224 128 175], [r r r]                        % overlong three-byte form
    [244 144 128 128], [r r r r]                  % above U+10FFFF
    [226 130], r                                  % ends inside a sequence
    [195 169 255], [from_utf8([195 169]) r]       % valid then invalid
    [128], r                                      % a lone continuation byte
    };
for k = 1:size(cases, 1)
    bytes = uint8(cases{k, 1});
    v = recon.msgpack.decode([uint8(160 + numel(bytes)), bytes]);
    expect_same(v, cases{k, 2}, sprintf('case %d', k));
end
end

function binary()
expect_same(recon.msgpack.decode(hex('c4 00')), zeros(1, 0, 'uint8'));
expect_same(recon.msgpack.decode(hex('c4 03 00 ff 10')), uint8([0 255 16]));
data = uint8(mod(0:299, 256));
expect_same(recon.msgpack.decode([hex('c5 01 2c'), data]), data);
expect_same(recon.msgpack.decode([hex('c6 00 00 01 2c'), data]), data);
end

function arrays()
expect_same(recon.msgpack.decode(hex('90')), cell(1, 0));
% A one-element array stays an array
expect_same(recon.msgpack.decode(hex('91 cb 3f f8 00 00 00 00 00 00')), {1.5});
expect_same(recon.msgpack.decode(hex('93 01 c3 a1 78')), {int64(1), true, 'x'});
expect_same(recon.msgpack.decode([hex('dc 00 10'), repmat(uint8(192), 1, 16)]), repmat({[]}, 1, 16));
expect_same(recon.msgpack.decode([hex('dd 00 00 00 02'), hex('c2 c3')]), {false, true});
end

function maps()
m = recon.msgpack.decode(hex('82 a1 62 01 a1 61 02'));
expect_true(isa(m, 'recon.msgpack.Map'));
% File order, not sorted
expect_same(m.Keys, {'b', 'a'});
expect_same(m.Values, {int64(1), int64(2)});
expect_same(count(m), 2);
expect_same(get(m, 'a'), int64(2));
m = recon.msgpack.decode(hex('80'));
expect_same(m.Keys, cell(1, 0));
m = recon.msgpack.decode([hex('de 00 01'), hex('a0 c0')]);
expect_same(get(m, ''), []);
expect_true(isKey(m, ''));
m = recon.msgpack.decode([hex('df 00 00 00 01'), hex('a1 6b c3')]);
expect_same(get(m, 'k'), true);
end

function repeated_keys()
% First position, last value: what pyrecon's dict gives
m = recon.msgpack.decode(hex('83 a1 61 01 a1 62 02 a1 61 03'));
expect_same(m.Keys, {'a', 'b'});
expect_same(m.Values, {int64(3), int64(2)});
end

function other_keys()
% Values may be maps with keys of any type (only metadata maps must use str keys)
m = recon.msgpack.decode(hex('83 01 a1 61 c3 a1 62 a1 31 a1 63'));
expect_same(m.Keys, {int64(1), true, '1'});
expect_same(get(m, int64(1)), 'a');
expect_same(get(m, true), 'b');
expect_same(get(m, '1'), 'c');
expect_true(~isKey(m, 1), 'a double key is not the int64 key');
m = recon.msgpack.decode(hex('82 01 a1 61 01 a1 62'));
expect_same(m.Keys, {int64(1)});
expect_same(m.Values, {'b'});
end

function map_lookups()
% Large maps are indexed on first lookup
n = 500;
keys = arrayfun(@(k) sprintf('v%d', k), 1:n, 'UniformOutput', false);
keys{250} = '';
values = num2cell(int64(1:n));
m = recon.msgpack.Map(keys, values);
for k = [1 2 249 250 251 n]
    expect_same(get(m, keys{k}), int64(k), keys{k});
end
expect_true(~isKey(m, 'absent'));
expect_same(get(m, 'absent', 'default'), 'default');
expect_error(@() get(m, 'absent'), 'recon:msgpack:noKey');
expect_same(get(m, "v7"), int64(7));
end

function nested()
v = recon.msgpack.decode(hex('82 a4 74 61 62 73 81 a1 54 82 a4 73 69 67 73 92 a1 78 a1 79 a3 61 6c 73 80 a4 6f 62 6a 73 80'));
tabs = get(v, 'tabs');
t = get(tabs, 'T');
expect_same(get(t, 'sigs'), {'x', 'y'});
expect_same(count(get(t, 'als')), 0);
expect_same(count(get(v, 'objs')), 0);
end

function position()
b = hex('01 a1 78 c3');
[v, p] = recon.msgpack.unpack(b, 2);
expect_same(v, 'x');
expect_same(p, 4);
[v, p] = recon.msgpack.unpack(b, p);
expect_same(v, true);
expect_same(p, 5);
[v, p] = recon.msgpack.unpack(b);
expect_same(v, int64(1));
expect_same(p, 2);
% A column vector is read the same
[v, p] = recon.msgpack.unpack(b', 2);
expect_same(v, 'x');
expect_same(p, 4);
end

function truncated_everywhere()
whole = hex(['86 a1 61 cb 3f f8 00 00 00 00 00 00 a1 62 92 cd 01 00 d3 00 00 00 00 00 00 00 01' ...
    ' a1 63 c4 02 01 02 a1 64 da 00 01 7a a1 65 ca 3f c0 00 00 a1 66 de 00 01 a0 c0']);
recon.msgpack.decode(whole);
for n = 0:numel(whole) - 1
    expect_error(@() recon.msgpack.decode(whole(1:n)), 'recon:msgpack:truncated');
end
end

function impossible_lengths()
% A few bytes declaring 2^32 - 1 elements are refused before anything is allocated
expect_error(@() recon.msgpack.decode(hex('dd ff ff ff ff c0')), 'recon:msgpack:truncated');
expect_error(@() recon.msgpack.decode(hex('df ff ff ff ff c0 c0')), 'recon:msgpack:truncated');
expect_error(@() recon.msgpack.decode(hex('db ff ff ff ff 61')), 'recon:msgpack:truncated');
expect_error(@() recon.msgpack.decode(hex('c6 ff ff ff ff 61')), 'recon:msgpack:truncated');
expect_error(@() recon.msgpack.decode(hex('dc 00 03 c0 c0')), 'recon:msgpack:truncated');
end

function ext_refused()
for b = {'d4 01 00', 'd5 01 00 00', 'd6 ff 00 00 00 00', 'd7 01 00 00 00 00 00 00 00 00', ...
        'c7 01 05 00', 'c8 00 01 05 00', 'c9 00 00 00 01 05 00', 'd8 01 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00'}
    expect_error(@() recon.msgpack.decode(hex(b{1})), 'recon:msgpack:ext');
end
end

function c1_refused()
expect_error(@() recon.msgpack.decode(hex('c1')), 'recon:msgpack:invalid');
end

function trailing_bytes()
expect_error(@() recon.msgpack.decode(hex('c0 c0')), 'recon:msgpack:trailing');
end

function needs_uint8()
expect_error(@() recon.msgpack.decode([146 1 2]), 'recon:msgpack:type');
expect_error(@() recon.msgpack.unpack('abc'), 'recon:msgpack:type');
end

function s = from_utf8(bytes)
% The characters of valid UTF-8 bytes, in MATLAB or Octave
if exist('OCTAVE_VERSION', 'builtin')
    s = char(uint8(bytes));
else
    s = native2unicode(uint8(bytes), 'UTF-8');
end
end

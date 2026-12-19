% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_gzip()
%TEST_GZIP  comp "gzip", the shuffle filter and unknown codecs (CLARIFICATIONS.md 7).
tests = {@crc32_values, @inflate_header_fields, @inflate_matches_platform, @shuffle_layout, ...
    @round_trip, @round_trip_unshuffled, @filter_in_header, @objects_unfiltered, ...
    @unknown_codec, @codec_values, @unknown_filter, @corrupt_blocks, @bad_shuffled_block, ...
    @writer_options, @converters_compress, @large_column};
end

function crc32_values()
expect_same(recon.internal.crc32(uint8('123456789')), 3421780262);   % 0xCBF43926
expect_same(recon.internal.crc32(uint8([])), 0);
expect_same(recon.internal.crc32(uint8('a')), 3904355907);           % 0xE8B7BE43
end

function inflate_header_fields()
% A member with FNAME (fixed Huffman codes, a match) and an empty one, as Python writes them
m = hex('1f8b08080000000002ff6e616d652e62696e004b4c4a4e8421858cd49c9c7c0046ac14e812000000');
expect_same(char(recon.internal.gunzip_member(m)), 'abcabcabcabc hello');
expect_same(recon.internal.gunzip_member(hex('1f8b08000000000002ff03000000000000000000')), ...
    zeros(1, 0, 'uint8'));
end

function inflate_matches_platform()
% The M-code inflate and the platform's gunzip agree with what the platform's gzip wrote:
% stored blocks (random bytes), dynamic Huffman codes with overlapping matches, tiny blocks
state = rand('state'); %#ok<RAND>
rand('state', 7); %#ok<RAND>
cleanup = onCleanup(@() rand('state', state)); %#ok<RAND>
data = {uint8(floor(rand(1, 70000) * 256)), uint8(repmat('abcdefgh', 1, 5000)), ...
    uint8([]), uint8(65), recon.msgpack.encode(sin(0:0.01:20)), ...
    uint8(mod(floor((1:30000) .^ 1.5), 251))};
z = recon.internal.gzip_blocks(data);
expect_same(recon.internal.gunzip_blocks(z, 'platform'), cellfun(@row, data, ...
    'UniformOutput', false));
expect_same(recon.internal.gunzip_blocks(z, 'm'), cellfun(@row, data, 'UniformOutput', false));
expect_same(recon.internal.gunzip_blocks({}), {});
end

function shuffle_layout()
bytes = recon.msgpack.encode([1.5, -2]);
s = recon.internal.shuffle(bytes, false);
expect_same(s(1), uint8(146));
expect_same(s(2:3), uint8([203 203]));           % the first byte of every record
expect_same(recon.internal.shuffle(s, true), bytes);
for n = [0 1 15 16 65535 65536]
    v = (1:n) / 3;
    for single_ = [false true]
        if single_
            v = single(v);
        end
        b = recon.msgpack.encode(v);
        if n == 1
            b = [recon.internal.msgpack_header('array', 1), b];   % one value is still an array
        end
        expect_same(recon.internal.shuffle(recon.internal.shuffle(b, false), true), b);
    end
end
expect_error(@() recon.internal.shuffle(recon.msgpack.encode(int64([1 2])), false), ...
    'recon:format:column');
expect_error(@() recon.internal.shuffle(recon.msgpack.encode({1, single(2)}), false), ...
    'recon:format:column');
end

function round_trip()
% float 64 and float 32 columns of 0, 1, 20 and 70000 values, through gzip and the shuffle
for n = [0 1 20 70000]
    path = [tempname() '.mld'];
    m = recon.MeldWriter(path, 'Compress', true);
    expect_same(m.Codec, 'gzip');
    expect_same(m.Shuffle, true);
    t = m.addTable('T');
    t.addSignal('d');
    t.addSignal('s', 'Float32', true);
    t.addSignal('i');
    t.addSignal('c');
    t.addAlias('minus_d', 'd', 'Transform', 'inv');
    m.finalize();
    d = (1:n)' / 7;
    t.write('d', d);
    t.write('s', single(d));
    t.write('i', int64(1:n));
    t.write('c', mod(1:n, 2) == 0);
    m.close();
    r = recon.openMeld(path);
    expect_same(r.Codec, 'gzip');
    expect_same(r.Compressed, true);
    tr = r.table('T');
    c = tr.columns({'d', 's', 'i', 'minus_d'});
    if n == 0
        expect_same(c{1}, zeros(0, 1));
    else
        expect_same(c{1}, d);
        expect_same(c{2}, double(single(d)));
        expect_same(c{3}, (1:n)');
        expect_same(c{4}, -d);
        expect_same(tr.data('c'), mod(1:n, 2)' == 0);
    end
    expect_same(tr.data('minus_d'), -tr.data('d'));   % from the cache
    delete(path);
end
end

function round_trip_unshuffled()
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
m = recon.MeldWriter(path, 'Compress', 'gzip', 'Shuffle', false);
t = m.addTable('T');
t.addSignal('d');
m.finalize();
t.write('d', 0:0.5:10);
m.close();
toff = header_of(path).get('tabs').get('T').get('toff');
expect_true(~toff.get('d').isKey('f'));
r = recon.openMeld(path);
expect_same(r.table('T').data('d'), (0:0.5:10)');
end

function filter_in_header()
% Float columns carry "f": "shuffle", aliases their signal's; others none; the header is
% rewritten shorter than its reservation and the rest is zero padding (6.2)
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
m = recon.MeldWriter(path, 'Compress', true);
t = m.addTable('T');
t.addSignal('d');
t.addSignal('i');
t.addSignal('e');
t.addAlias('a', 'd', 'Transform', 'aff(2,1)');
t.addAlias('b', 'i');
m.finalize();
t.write('d', [1 2 3]);
t.write('i', int32([1 2 3]));
t.write('e', logical([1 0 1]));
m.close();
[h, hlen, bytes] = header_of(path);
expect_same(h.get('comp'), 'gzip');
toff = h.get('tabs').get('T').get('toff');
expect_same(toff.get('d').get('f'), 'shuffle');
expect_same(toff.get('a').get('f'), 'shuffle');
expect_true(~toff.get('i').isKey('f'));
expect_true(~toff.get('b').isKey('f'));
expect_true(~toff.get('e').isKey('f'));
first = double(toff.get('d').get('i'));
expect_true(first > 18 + hlen);
expect_true(all(bytes(19 + hlen:first) == 0));
t = table_in(path, 'T');
expect_same(t.data('a'), [3; 5; 7]);
end

function objects_unfiltered()
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
m = recon.MeldWriter(path, 'Compress', true);
o = m.addObject('O');
m.finalize();
o.write(struct('a', [1.5 2.5], 'b', 'text'));
m.close();
h = header_of(path);
expect_true(~h.get('objs').get('O').isKey('f'));
r = recon.openMeld(path);
f = fields_of(r, 'O');
expect_same(f.get('a'), {1.5, 2.5});
expect_same(f.get('b'), 'text');
end

function unknown_codec()
% 7.5: any other comp is a codec no reader knows: the header opens, the data is refused
header = map('fmeta', map('title', 'x'), 'tabs', map('T', map('vars', {'x'}, ...
    'toff', map('x', map('i', 'i:1', 'l', 'l:1')), 'vmeta', map('x', map('units', 'm')))), ...
    'objs', map('O', map('i', 'i:2', 'l', 'l:2')), 'comp', 'lzma');
bytes = build_meld(header, {[1.5 2.5], map('a', 1)});
r = recon.openMeld(bytes);
expect_same(r.Codec, 'lzma');
expect_same(r.Compressed, true);
expect_same(r.Metadata.get('title'), 'x');
t = r.table('T');
expect_same(t.variableMetadata('x').get('units'), 'm');
expect_true(t.isAvailable('x'));
expect_error(@() t.data('x'), 'recon:data:codec');
expect_error(@() t.columns({'x'}), 'recon:data:codec');
expect_error(@() fields_of(r, 'O'), 'recon:data:codec');
expect_error(@() recon.dump(bytes), 'recon:data:codec');
end

function codec_values()
cases = {{true, 'bzip2'}, {false, 'none'}, {[], 'none'}, {'gzip', 'gzip'}, {int64(1), '?'}, ...
    {3.5, '?'}, {'', ''}, {'none', '"none"'}, {map('a', 1), '?'}};
for k = 1:numel(cases)
    header = map('tabs', map('T', map('vars', {'x'}, 'toff', map('x', map('i', 'i:1', ...
        'l', 'l:1')))), 'objs', map(), 'comp', cases{k}{1});
    r = recon.openMeld(build_meld(header, {[1 2]}));
    expect_same(r.Codec, cases{k}{2});
    expect_same(r.Compressed, ~strcmp(cases{k}{2}, 'none'));
    t = r.table('T');
    switch cases{k}{2}
        case 'none'
            expect_same(t.data('x'), [1; 2]);
        case 'bzip2'
            expect_error(@() t.data('x'), 'recon:data:compressed');
        case 'gzip'
            expect_error(@() t.data('x'), 'recon:data:corrupt');   % not a gzip member
        otherwise
            expect_error(@() t.data('x'), 'recon:data:codec');
    end
end
end

function unknown_filter()
gz = recon.internal.gzip_blocks({recon.msgpack.encode([1.5 2.5])});
cases = {{'gzip', 'delta', gz{1}}, {'gzip', 5, gz{1}}, {false, 'shuffle', [1.5 2.5]}, ...
    {[], 'shuffle', [1.5 2.5]}};
for k = 1:numel(cases)
    c = cases{k};
    header = map('tabs', map('T', map('vars', {'x', 'y'}, 'toff', map( ...
        'x', map('i', 'i:1', 'l', 'l:1', 'f', c{2}), 'y', map('i', 'i:1', 'l', 'l:1')))), ...
        'objs', map(), 'comp', c{1});
    t = table_in(build_meld(header, c(3)), 'T');
    expect_error(@() t.data('x'), 'recon:data:filter');
    expect_same(t.data('y'), [1.5; 2.5]);   % the same block, read without the filter
end
end

function corrupt_blocks()
% A gzip block that does not decompress: recon:data:corrupt, from every path
good = recon.internal.gzip_blocks({recon.msgpack.encode((1:500) / 3)});
good = good{1};
flipped = good;
flipped(30) = bitxor(flipped(30), 255);
crc = good;
crc(end - 5) = bitxor(crc(end - 5), 1);
bad = {good(1:end - 20), flipped, crc, good(1:10), [good, uint8([31 139])], ...
    uint8('not gzip at all, but long enough')};
for k = 1:numel(bad)
    header = map('tabs', map('T', map('vars', {'x', 'y'}, 'toff', map( ...
        'x', map('i', 'i:1', 'l', 'l:1'), 'y', map('i', 'i:2', 'l', 'l:2')))), ...
        'objs', map(), 'comp', 'gzip');
    t = table_in(build_meld(header, {bad{k}, good}), 'T');
    expect_error(@() t.data('x'), 'recon:data:corrupt');
    expect_error(@() t.columns({'y', 'x'}), 'recon:data:corrupt');
    expect_same(t.data('y'), ((1:500) / 3)');
    expect_error(@() recon.internal.gunzip_member(bad{k}), 'recon:data:corrupt');
end
end

function bad_shuffled_block()
% "f": "shuffle" on a block that is not a column of floats of one width
blocks = recon.internal.gzip_blocks({recon.msgpack.encode(int64([1 2 3])), ...
    recon.msgpack.encode({1.5, single(2)})});
for k = 1:2
    header = map('tabs', map('T', map('vars', {'x'}, 'toff', map( ...
        'x', map('i', 'i:1', 'l', 'l:1', 'f', 'shuffle')))), 'objs', map(), 'comp', 'gzip');
    t = table_in(build_meld(header, blocks(k)), 'T');
    expect_error(@() t.data('x'), 'recon:format:column');
end
end

function writer_options()
path = [tempname() '.mld'];
expect_error(@() recon.MeldWriter(path, 'Shuffle', true), 'recon:arguments');
expect_error(@() recon.MeldWriter(path, 'Compress', 'bzip2'), 'recon:arguments');
expect_error(@() recon.MeldWriter(path, 'Compress', 2), 'recon:arguments');
expect_error(@() recon.MeldWriter(path, 'Compress', true, 'Shuffle', 'yes'), 'recon:arguments');
m = recon.MeldWriter(path, 'Compress', 'none');
expect_same(m.Codec, 'none');
expect_same(m.Shuffle, false);
m = recon.MeldWriter(path);
expect_same(m.Codec, 'none');
m.close();
expect_same(header_of(path).get('comp'), false);
delete(path);
expect_error(@() recon.save([tempname() '.wll'], struct('t', [1 2]), 'Compress', true), ...
    'recon:arguments');
end

function converters_compress()
wall = fullfile(fileparts(mfilename('fullpath')), 'fixtures', 'wall-full', 'full.wll');
expected = read_json(fullfile(fileparts(wall), 'expected.json'));
values = expected.Values;
values{strcmp(expected.Keys, 'format')} = 'meld';
expected = recon.msgpack.Map(expected.Keys, values);
for shuffle = [true false]
    path = [tempname() '.mld'];
    recon.wall2meld(wall, path, 'Compress', true, 'Shuffle', shuffle);
    r = recon.openMeld(path);
    expect_same(r.Codec, 'gzip');
    expect_canonical(expected, canonical(r));
    delete(path);
end
path = [tempname() '.mld'];
recon.save(path, struct('time', (0:4)', 'x', (0:4)' .^ 2), 'Compress', true);
r = recon.openMeld(path);
expect_same(r.Codec, 'gzip');
t = r.table(r.TableNames{1});
expect_same(t.data('x'), (0:4)' .^ 2);
toff = header_of(path).get('tabs').get(r.TableNames{1}).get('toff');
expect_same(toff.get('x').get('f'), 'shuffle');
delete(path);
end

function large_column()
% A larger file: several tables of 100 000 samples, read with one columns call each
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
m = recon.MeldWriter(path, 'Compress', true);
t = m.addTable('T');
names = arrayfun(@(k) sprintf('x%d', k), 1:8, 'UniformOutput', false);
for k = 1:numel(names)
    t.addSignal(names{k});
end
m.finalize();
time = (0:99999)' * 1e-3;
for k = 1:numel(names)
    t.write(names{k}, sin(k * time));
end
m.close();
t = table_in(path, 'T');
c = t.columns(names);
for k = 1:numel(names)
    expect_same(c{k}, sin(k * time));
end
info = dir(path);
expect_true(info.bytes < 8 * 100000 * 9);
end

function v = row(v)
v = reshape(v, 1, []);
if isempty(v)
    v = zeros(1, 0, 'uint8');
end
end

function t = table_in(source, name)
r = recon.openMeld(source);
t = r.table(name);
end

function value = fields_of(r, name)
o = r.object(name);
value = o.fields();
end

function [h, hlen, bytes] = header_of(path)
fid = fopen(path, 'r');
bytes = reshape(fread(fid, Inf, '*uint8'), 1, []);
fclose(fid);
hlen = double(bytes(15:18)) * [16777216; 65536; 256; 1];
h = recon.msgpack.decode(bytes(19:18 + hlen));
end

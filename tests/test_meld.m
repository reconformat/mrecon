% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_meld()
tests = {@reads_columns, @column_types, @big_integers, @missing_data, @aliases_share_a_block, ...
    @nearby_blocks_read_together, @cache_limit, @large_header, @bad_blocks, ...
    @invalid_transform, @unknown_names, @columns_differ_in_length, @objects, ...
    @identifier, @url_with_range, @url_without_range};
end

function bytes = sample()
% Table T: x (float 64), y = alias of x with inv, n (ints); object o
toff = map('x', map('i', 'i:1', 'l', 'l:1'), 'y', map('i', 'i:1', 'l', 'l:1', 't', 'inv'), ...
    'n', map('i', 'i:2', 'l', 'l:2'));
header = map('fmeta', map('title', 'sample'), 'comp', false, ...
    'tabs', map('T', map('vars', {'x', 'y', 'n'}, 'toff', toff, ...
    'tmeta', map('kind', 'continuous'), 'vmeta', map('x', map('units', 'm')))), ...
    'objs', map('o', map('i', 'i:3', 'l', 'l:3', 'ometa', map('about', 'o'))));
bytes = build_meld(header, {[0.5 1.5 2.5], int64([1 2 3]), map('a', 1, 'b', 'two')});
end

function reads_columns()
m = recon.openMeld(sample());
expect_same(m.Format, 'meld');
expect_same(m.TableNames, {'T'});
expect_same(m.ObjectNames, {'o'});
expect_same(m.Metadata.get('title'), 'sample');
expect_same(m.Compressed, false);
t = m.table('T');
expect_same(t.Variables, {'x', 'y', 'n'});
expect_same(t.Metadata.get('kind'), 'continuous');
expect_same(t.variableMetadata('x').get('units'), 'm');
expect_same(count(t.variableMetadata('n')), 0);
expect_same(t.data('x'), [0.5; 1.5; 2.5]);
expect_same(t.data('y'), [-0.5; -1.5; -2.5]);
expect_same(t.data('n'), [1; 2; 3]);
expect_same(t.transform('y'), 'inv');
expect_same(t.transform('x'), '');
found = m.tableOf('n');
expect_same(found.Name, 'T');
expect_same(m.tableOf('nothing'), []);
c = t.columns({'n', 'x'});
expect_same(c, {[1; 2; 3], [0.5; 1.5; 2.5]});
end

function column_types()
toff = map('b', map('i', 'i:1', 'l', 'l:1'), 's', map('i', 'i:2', 'l', 'l:2'), ...
    'f', map('i', 'i:3', 'l', 'l:3'), 'z', map('i', 'i:4', 'l', 'l:4'));
header = map('tabs', map('T', map('vars', {'b', 's', 'f', 'z'}, 'toff', toff)));
m = recon.openMeld(build_meld(header, {[true false true], {'a', 'bc', ''}, ...
    single([0.1 2 3]), {1, [], 2.5}}));
t = m.table('T');
expect_same(t.data('b'), [true; false; true]);
expect_same(t.data('s'), {'a'; 'bc'; ''});
expect_same(t.data('f'), double(single([0.1; 2; 3])));
expect_same(t.data('z'), {1; []; 2.5});   % encode writes doubles as float 64
expect_same(t.numbers('z'), [1; NaN; 2.5]);
expect_same(t.numbers('b'), [1; 0; 1]);
expect_error(@() t.numbers('s'), 'recon:data:notNumeric');
end

function big_integers()
% Integers a double cannot hold stay exact
toff = map('a', map('i', 'i:1', 'l', 'l:1'), 'u', map('i', 'i:2', 'l', 'l:2'), ...
    'n', map('i', 'i:1', 'l', 'l:1', 't', 'inv'));
header = map('tabs', map('T', map('vars', {'a', 'u', 'n'}, 'toff', toff)));
big = int64(2) ^ 60 + 1;
m = recon.openMeld(build_meld(header, {[int64(1), big], [uint64(5), intmax('uint64')]}));
t = m.table('T');
expect_same(t.data('a'), [int64(1); big]);
expect_same(t.data('u'), [uint64(5); intmax('uint64')]);
expect_same(t.data('n'), [int64(-1); -big]);
end

function missing_data()
% 6.4: an i or l that is not an unsigned integer (a placeholder) means missing data
toff = map('x', map('i', 'i:1', 'l', 'l:1'), 'p', map('i', '????', 'l', '????'), ...
    'q', map('i', int64(-1), 'l', 'l:1'), 'r', map('l', 'l:1'));
header = map('tabs', map('T', map('vars', {'x', 'p', 'q', 'r', 'none'}, 'toff', toff)), ...
    'objs', map('o', map('i', '????????', 'l', '????????')));
m = recon.openMeld(build_meld(header, {[1 2]}));
t = m.table('T');
expect_true(t.isAvailable('x'));
for v = {'p', 'q', 'r', 'none'}
    expect_true(~t.isAvailable(v{1}));
    expect_error(@() t.data(v{1}), 'recon:data:missing');
end
expect_same(t.data('x'), [1; 2]);
o = m.object('o');
expect_true(~o.isAvailable());
expect_error(@() o.fields(), 'recon:data:missing');
end

function aliases_share_a_block()
s = CountingSource(sample());
m = recon.openMeld(s);
expect_same(s.Reads, 1);   % the header, in one read
t = m.table('T');
t.data('x');
expect_same(s.Reads, 2);
t.data('y');               % the alias decodes nothing new
t.data('x');
expect_same(s.Reads, 2);
m.clearCache();
t.data('y');
expect_same(s.Reads, 3);
end

function nearby_blocks_read_together()
s = CountingSource(sample());
m = recon.openMeld(s);
t = m.table('T');
t.columns({'x', 'n', 'y'});
expect_same(s.Reads, 2);
end

function cache_limit()
s = CountingSource(sample());
m = recon.openMeld(s, 'CacheBytes', 0);
t = m.table('T');
t.data('x');
t.data('x');
expect_same(s.Reads, 3);
end

function large_header()
% A header over 64 KiB takes a second read
names = arrayfun(@(k) sprintf('%s_%05d', repmat('a_long_variable_name', 1, 4), k), 1:800, ...
    'UniformOutput', false);
entries = repmat({map('i', 'i:1', 'l', 'l:1')}, 1, numel(names));
header = map('tabs', map('T', map('vars', names, ...
    'toff', recon.msgpack.Map(names, entries))));
s = CountingSource(build_meld(header, {[1 2 3]}));
m = recon.openMeld(s);
expect_same(s.Reads, 2);
t = m.table('T');
expect_same(numel(t.Variables), 800);
expect_same(t.data(names{end}), [1; 2; 3]);
end

function bad_blocks()
% 1.3.3: a block inside the header, or past the end of the file
header = map('tabs', map('T', map('vars', {'h', 'e', 'x'}, 'toff', map( ...
    'h', map('i', uint64(5), 'l', 'l:1'), 'e', map('i', 'i:1', 'l', uint64(1000)), ...
    'x', map('i', 'i:1', 'l', 'l:1')))));
m = recon.openMeld(build_meld(header, {[1 2]}));
t = m.table('T');
expect_error(@() t.data('h'), 'recon:format:block');
expect_error(@() t.data('e'), 'recon:format:truncated');
expect_same(t.data('x'), [1; 2]);
% A block that is not an array, or has bytes after its array
header = map('tabs', map('T', map('vars', {'a', 'b'}, 'toff', map( ...
    'a', map('i', 'i:1', 'l', 'l:1'), 'b', map('i', 'i:2', 'l', 'l:2')))));
m = recon.openMeld(build_meld(header, {map('k', 1), uint8([146 1 2 3])}));
t = m.table('T');
expect_error(@() t.data('a'), 'recon:format:column');
expect_error(@() t.data('b'), 'recon:format:column');
end

function invalid_transform()
% 8.3: reported, and the values read untransformed
header = map('tabs', map('T', map('vars', {'x'}, 'toff', map( ...
    'x', map('i', 'i:1', 'l', 'l:1', 't', 'scale(2)')))));
m = recon.openMeld(build_meld(header, {[1 2]}));
t = m.table('T');
lastwarn('');
state = warning('off', 'recon:transform:invalid');
values = t.data('x');
warning(state);
[~, id] = lastwarn();
expect_same(id, 'recon:transform:invalid');
expect_same(values, [1; 2]);
end

function unknown_names()
m = recon.openMeld(sample());
expect_error(@() m.table('U'), 'recon:name:unknown');
expect_error(@() m.object('U'), 'recon:name:unknown');
t = m.table('T');
expect_error(@() t.data('nothing'), 'recon:name:unknown');
expect_error(@() t.variableMetadata('nothing'), 'recon:name:unknown');
expect_true(~t.has('nothing'));
end

function columns_differ_in_length()
header = map('tabs', map('T', map('vars', {'a', 'b'}, 'toff', map( ...
    'a', map('i', 'i:1', 'l', 'l:1'), 'b', map('i', 'i:2', 'l', 'l:2')))));
m = recon.openMeld(build_meld(header, {[1 2], [1 2 3]}));
t = m.table('T');
expect_same(t.data('a'), [1; 2]);
expect_error(@() t.columns({'a', 'b'}), 'recon:format:column');
end

function objects()
m = recon.openMeld(sample());
o = m.object('o');
expect_same(o.Metadata.get('about'), 'o');
expect_true(o.isAvailable());
f = o.fields();
expect_same(f.Keys, {'a', 'b'});
expect_same(f.Values, {1, 'two'});
end

function identifier()
w = build_wall(map('tabs', map()), {});
expect_error(@() recon.openMeld(w), 'recon:format:identifier');
expect_error(@() recon.openMeld(uint8('recon:meld:v0')), 'recon:format:identifier');
expect_error(@() recon.openMeld(uint8('recon:meld:v01')), 'recon:format:truncated');
expect_error(@() recon.openMeld([uint8('recon:meld:v01') 0 0 0 9 128]), ...
    'recon:format:truncated');
expect_error(@() recon.openMeld([uint8('recon:meld:v01') 0 0 0 1 193]), 'recon:format:header');
m = recon.open(sample());
expect_same(class(m), 'recon.MeldReader');
expect_error(@() recon.open(uint8('recon:meld:v02xxxxxxxx')), 'recon:format:identifier');
end

function url_with_range()
base = http_base();
for name = {'meld-float64', 'meld-types', 'meld-jrecon-style', 'meld-compressed'}
    check_fixture(name{1}, [base '/range/']);
end
% The header in one request, then one per block
s = recon.source.Url([base '/range/meld-float64/float64.mld']);
m = recon.openMeld(s);
expect_same(s.Requests, 1);
t = m.table(m.TableNames{1});
t.data(t.Variables{1});
expect_true(s.Requests <= 2);
end

function url_without_range()
base = http_base();
for name = {'meld-float64', 'meld-unicode'}
    check_fixture(name{1}, [base '/norange/']);
end
end

function base = http_base()
base = getenv('RECON_TEST_HTTP');
if isempty(base)
    skip_test('RECON_TEST_HTTP is not set (start tests/http_server.py tests/fixtures)');
end
end

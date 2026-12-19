% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_wall()
tests = {@reads_rows, @aliases, @alias_of_unknown_signal, @mixed_rows, @strings_and_nil, ...
    @objects, @several_keys_and_undeclared, @truncated_tail, @corrupt_entry, ...
    @wrong_row_length, @refresh_growing_file, @large_header, @many_rows, @identifier, ...
    @url_with_range, @url_without_range};
end

function h = header()
h = map('fmeta', map('title', 'w'), 'tabs', map( ...
    'T', map('sigs', {'time', 'x'}, 'als', map('y', map('s', 'x', 't', 'aff(2,1)')), ...
    'tmeta', map('kind', 'c'), 'vmeta', map('x', map('units', 'm')))), ...
    'objs', map('o', map('about', 'o')));
end

function reads_rows()
w = recon.openWall(build_wall(header(), {map('T', {0, 1.5}), map('T', {0.5, 2.5})}));
expect_same(w.Format, 'wall');
expect_same(w.TableNames, {'T'});
expect_same(w.ObjectNames, {'o'});
expect_same(w.Metadata.get('title'), 'w');
expect_same(w.Truncated, false);
t = w.table('T');
expect_same(t.Signals, {'time', 'x'});
expect_same(t.Aliases, {'y'});
expect_same(t.Variables, {'time', 'x', 'y'});
expect_same(t.RowCount, 2);
expect_same(t.data('time'), [0; 0.5]);
expect_same(t.data('x'), [1.5; 2.5]);
expect_same(t.Metadata.get('kind'), 'c');
expect_same(t.variableMetadata('x').get('units'), 'm');
expect_same(t.columns({'x', 'time'}), {[1.5; 2.5], [0; 0.5]});
found = w.tableOf('y');
expect_same(found.Name, 'T');
end

function aliases()
w = recon.openWall(build_wall(header(), {map('T', {0, 1.5}), map('T', {0.5, 2.5})}));
t = w.table('T');
expect_same(t.aliasOf('y'), 'x');
expect_same(t.aliasOf('x'), '');
expect_same(t.transform('y'), 'aff(2,1)');
expect_same(t.data('y'), [4; 6]);
end

function alias_of_unknown_signal()
h = map('tabs', map('T', map('sigs', {'a'}, 'als', map('b', map('s', 'zz'), 'c', map('s', 'a')))));
w = recon.openWall(build_wall(h, {map('T', {int64(1)})}));
t = w.table('T');
expect_true(~t.isAvailable('b'));
expect_true(t.isAvailable('c'));
expect_error(@() t.data('b'), 'recon:data:missing');
expect_same(t.data('c'), 1);
end

function mixed_rows()
% Rows holding arrays are decoded one at a time and merged in file order
h = map('tabs', map('T', map('sigs', {'a', 'b'})));
w = recon.openWall(build_wall(h, {map('T', {int64(1), 2.5}), map('T', {{1, 2}, 3.5}), ...
    map('T', {int64(3), 4.5})}));
t = w.table('T');
expect_same(t.data('a'), {int64(1); {1, 2}; int64(3)});
expect_same(t.data('b'), [2.5; 3.5; 4.5]);
% Numbers of several formats in one column
w = recon.openWall(build_wall(h, {map('T', {int64(1), single(0.5)}), ...
    map('T', {int64(-300), single(1.5)}), map('T', {int64(70000), single(2)})}));
t = w.table('T');
expect_same(t.data('a'), [1; -300; 70000]);
expect_same(t.data('b'), [0.5; 1.5; 2]);
end

function strings_and_nil()
h = map('tabs', map('T', map('sigs', {'s', 'n', 'b'})));
long = repmat('x', 1, 300);
w = recon.openWall(build_wall(h, {map('T', {'a', [], true}), map('T', {long, 1.5, false})}));
t = w.table('T');
expect_same(t.data('s'), {'a'; long});
expect_same(t.data('n'), {[]; 1.5});
expect_same(t.numbers('n'), [NaN; 1.5]);
expect_same(t.data('b'), [true; false]);
end

function objects()
% 5.1.5: field entries applied in order; a later value replaces, nested maps are not merged
w = recon.openWall(build_wall(header(), {map('o', map('a', 1, 'n', map('p', 1, 'q', 2))), ...
    map('T', {0, 1}), map('o', map('b', 'two', 'n', map('p', 3), 'a', []))}));
o = w.object('o');
expect_same(o.Metadata.get('about'), 'o');
f = o.fields();
expect_same(f.Keys, {'a', 'n', 'b'});
expect_same(f.get('a'), []);
expect_same(f.get('b'), 'two');
n = f.get('n');
expect_same(n.Keys, {'p'});
end

function several_keys_and_undeclared()
% Entries for undeclared names are skipped (5.1.4); one with several keys is read in turn
entries = {map('T', {0, 1}), map('other', {1, 2, 3}), map('T', {1, 2}, 'o', map('a', 1)), ...
    recon.msgpack.Map({int64(5)}, {1}), map('T', {2, 3})};
w = recon.openWall(build_wall(header(), entries));
t = w.table('T');
expect_same(t.data('time'), [0; 1; 2]);
expect_same(w.Truncated, false);
f = w.object('o').fields();
expect_same(f.get('a'), 1);
end

function truncated_tail()
% 9.1: the complete rows, reported but not thrown
bytes = build_wall(header(), {map('T', {0, 1}), map('T', {1, 2})});
for cut = [1 2 5 9]
    lastwarn('');
    state = warning('off', 'recon:wall:truncated');
    w = recon.openWall(bytes(1:end - cut));
    warning(state);
    [~, id] = lastwarn();
    expect_same(id, 'recon:wall:truncated');
    expect_same(w.Truncated, true);
    expect_same(w.Corrupt, false);
    expect_same(w.table('T').data('time'), 0);
end
end

function corrupt_entry()
% 9.2: an entry that cannot be decoded stops reading there; later entries are not read
bad = uint8([129 161 84 146 203]);  % {"T": [float 32 cut short ...
bytes = build_wall(header(), {map('T', {0, 1}), map('o', map('a', 1)), bad, map('T', {1, 2})});
state = warning('off', 'recon:wall:corrupt');
w = recon.openWall(bytes);
warning(state);
expect_same(w.Truncated, true);
expect_same(w.Corrupt, true);
expect_same(w.table('T').data('time'), 0);
expect_same(w.object('o').fields().get('a'), 1);
expect_same(w.refresh(), 0);
% An entry of length 0, as legacy-crecon-broken-wall has
state = warning('off', 'recon:wall:corrupt');
w = recon.openWall(build_wall(header(), {uint8([]), map('T', {1, 2})}));
warning(state);
expect_same(w.Corrupt, true);
expect_same(w.table('T').RowCount, 0);
end

function wrong_row_length()
state = warning('off', 'recon:wall:corrupt');
w = recon.openWall(build_wall(header(), {map('T', {0, 1}), map('T', {1, 2, 3})}));
warning(state);
expect_same(w.Corrupt, true);
expect_same(w.table('T').RowCount, 1);
% A row with bytes after its array
state = warning('off', 'recon:wall:corrupt');
w = recon.openWall(build_wall(header(), {map('T', {0, 1}), uint8([129 161 84 146 1 2 3])}));
warning(state);
expect_same(w.Corrupt, true);
expect_same(w.table('T').RowCount, 1);
end

function refresh_growing_file()
% A wall being written: read it, then read what was added since
path = [tempname() '.wll'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
bytes = build_wall(header(), {map('T', {0, 1}), map('T', {1, 2}), map('T', {2, 3})});
entry = numel(build_wall(header(), {map('T', {0, 1})})) - numel(build_wall(header(), {}));
write_bytes(path, bytes(1:end - entry + 3));
state = warning('off', 'recon:wall:truncated');
w = recon.openWall(path);
warning(state);
t = w.table('T');
expect_same(t.data('time'), [0; 1]);
expect_same(w.Truncated, true);
write_bytes(path, bytes);
expect_same(w.refresh(), 1);
expect_same(t.data('time'), [0; 1; 2]);
expect_same(t.data('y'), [3; 5; 7]);
expect_same(w.Truncated, false);
expect_same(w.refresh(), 0);
end

function large_header()
% A header over 64 KiB: the entries come from a second read
names = arrayfun(@(k) sprintf('%s_%05d', repmat('a_long_signal_name', 1, 5), k), 1:800, ...
    'UniformOutput', false);
h = map('tabs', map('T', map('sigs', names)));
row = num2cell(1:800);
w = recon.openWall(build_wall(h, {map('T', row), map('T', row)}));
t = w.table('T');
expect_same(t.RowCount, 2);
expect_same(t.data(names{end}), [800; 800]);
end

function many_rows()
% 20 000 rows of 20 doubles, decoded column-wise
h = map('tabs', map('T', map('sigs', arrayfun(@(k) sprintf('s%d', k), 1:20, ...
    'UniformOutput', false))));
one = recon.msgpack.encode(map('T', num2cell(1:20)));
entry = [uint8([0 0 0 numel(one)]), one];
rows = 20000;
body = repmat(entry, 1, rows);
% each row's first value is its index
% length (4 bytes), map (1), key "T" (2), array 16 (3), then the float 64 marker
first = numel(entry) * (0:rows - 1) + 11;
values = typecast(swapbytes((1:rows)'), 'uint8');
body(bsxfun(@plus, first', 1:8)) = reshape(values, 8, [])';
head = build_wall(h, {});
tic;
w = recon.openWall([head, body]);
t = w.table('T');
elapsed = toc;
expect_same(t.RowCount, rows);
expect_same(t.data('s1'), (1:rows)');
expect_same(t.data('s20'), repmat(20, rows, 1));
fprintf('        (%d rows x 20 in %.2f s)\n', rows, elapsed);
end

function identifier()
expect_error(@() recon.openWall(build_meld(map(), {})), 'recon:format:identifier');
w = recon.open(build_wall(header(), {}));
expect_same(class(w), 'recon.Wall');
expect_same(w.table('T').RowCount, 0);
expect_same(w.table('T').data('x'), zeros(0, 1));
end

function url_with_range()
base = http_base();
for name = {'wall-full', 'wall-truncated-entry', 'legacy-crecon-wall'}
    check_fixture(name{1}, [base '/range/']);
end
end

function url_without_range()
base = http_base();
for name = {'wall-interleaved', 'wall-truncated-length'}
    check_fixture(name{1}, [base '/norange/']);
end
end

function base = http_base()
base = getenv('RECON_TEST_HTTP');
if isempty(base)
    skip_test('RECON_TEST_HTTP is not set (start tests/http_server.py tests/fixtures)');
end
end

function write_bytes(path, bytes)
fid = fopen(path, 'w');
fwrite(fid, bytes, 'uint8');
fclose(fid);
end

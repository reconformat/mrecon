% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_matrices()
tests = {@matrix_with_time, @matrix_without_time, @matrix_refusals, @struct_with_time_field, ...
    @mat_v4, @mat_v6_v7, @mat_v73, @to_struct, @to_struct_file, @to_matrix, @round_trip};
end

function path = temp_file(ext)
path = [tempname() ext];
end

function t = meld_table(path, name)
r = recon.openMeld(path);
t = r.table(name);
end

function matrix_with_time()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
time = (0:0.25:1)';
y = [sin(time), cos(time)];
names = recon.save(path, y, 'Time', time, 'Names', {'s', 'c'}, 'Name', 'run');
expect_same(names, {'run'});
t = meld_table(path, 'run');
expect_same(t.Variables, {'time', 's', 'c'});
expect_same(t.data('time'), time);
expect_same(t.data('c'), cos(time));
% default names, and a matrix with a column per sample
recon.save(path, y.', 'Time', time');
t = meld_table(path, 'data');
expect_same(t.Variables, {'time', 'data[1]', 'data[2]'});
expect_same(t.data('data[1]'), sin(time));
% one column keeps the table's name
recon.save(path, y(:, 1), 'Time', time, 'Name', 'x');
t = meld_table(path, 'x');
expect_same(t.Variables, {'time', 'x'});
end

function matrix_without_time()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
recon.save(path, magic(3), 'Name', 'm');
t = meld_table(path, 'm');
expect_same(t.Variables, {'m[1]', 'm[2]', 'm[3]'});
expect_same(t.data('m[2]'), [1; 5; 9]);
recon.save(path, 1:4, 'Name', 'row');
t = meld_table(path, 'row');
expect_same(t.data('row'), (1:4)');
end

function matrix_refusals()
path = temp_file('.mld');
cleanup = onCleanup(@() remove(path)); %#ok<NASGU>
expect_error(@() recon.save(path, ones(3, 2), 'Time', 1:4), 'recon:convert:length');
expect_error(@() recon.save(path, ones(3, 2), 'Names', {'a'}), 'recon:arguments');
expect_error(@() recon.save(path, struct('a', 1), 'Names', {'a'}), 'recon:arguments');
expect_error(@() recon.save(path, struct('a', 1), 'Time', 1), 'recon:arguments');
expect_error(@() recon.save(path, ones(3, 2), 'Time', ones(3, 2)), 'recon:arguments');
end

function remove(path)
if exist(path, 'file')
    delete(path);
end
end

function struct_with_time_field()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
s.v = (1:4)';
s.y = [(1:4)', (5:8)'];
s.wide = [1 2 3 4; 5 6 7 8];
s.t = (0:3)';
recon.save(path, s, 'Name', 'run');
t = meld_table(path, 'run');
expect_same(t.Variables, {'t', 'v', 'y[1]', 'y[2]', 'wide[1]', 'wide[2]'});
expect_same(t.data('wide[2]'), (5:8)');
expect_same(recon.internal.time_variable(t, []), 't');
end

function mat_v4()
mat = temp_file('.mat');
path = temp_file('.mld');
cleanup = onCleanup(@() cellfun(@remove, {mat, path})); %#ok<NASGU>
t = (0:4)';
Y = [t.^2, -t];
save(mat, 't', 'Y', '-v4');
[~, base] = fileparts(mat);
recon.save(path, mat);
tb = meld_table(path, base);
expect_same(tb.Variables, {'t', 'Y[1]', 'Y[2]'});
expect_same(tb.data('Y[1]'), t.^2);
end

function mat_v6_v7()
mat = temp_file('.mat');
path = temp_file('.mld');
cleanup = onCleanup(@() cellfun(@remove, {mat, path})); %#ok<NASGU>
time = (0:3)';
results = struct('pos', time * 2, 'flags', logical([1; 0; 1; 0]), 'count', int16([1; 2; 3; 4]));
for format = {'-v6', '-v7'}
    save(mat, 'time', 'results', format{1});
    [~, base] = fileparts(mat);
    recon.save(path, mat);
    % a struct variable of the same length joins the time's table, its fields as NAME.FIELD
    r = recon.openMeld(path);
    expect_same(r.TableNames, {base});
    tb = r.table(base);
    expect_same(tb.Variables, {'time', 'results.pos', 'results.flags', 'results.count'});
    expect_same(tb.data('results.flags'), logical([1; 0; 1; 0]));
    expect_same(tb.data('results.count'), [1; 2; 3; 4]);
end
end

function mat_v73()
% v7.3 (HDF5) files: MATLAB writes them; Octave reads them only when built with HDF5
if recon.internal.is_octave()
    skip_test('Octave cannot write a v7.3 file to test with');
end
mat = temp_file('.mat');
path = temp_file('.mld');
cleanup = onCleanup(@() cellfun(@remove, {mat, path})); %#ok<NASGU>
time = (0:3)';
x = time + 1;
save(mat, 'time', 'x', '-v7.3');
[~, base] = fileparts(mat);
recon.save(path, mat);
tb = meld_table(path, base);
expect_same(tb.Variables, {'time', 'x'});
expect_same(tb.data('x'), time + 1);
end

function to_struct()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
m = recon.MeldWriter(path);
w = m.addTable('T');
for n = {'time', 'bus.a', 'm/b[1]', 'm/b[2]', '1st', 'for', 'bus_a', 'text'}
    w.addSignal(n{1});
end
w.addAlias('neg', 'bus.a', 'Transform', 'inv');
m.finalize();
w.write('time', [0 1]);
w.write('bus.a', [1 2]);
w.write('m/b[1]', [3 4]);
w.write('m/b[2]', [5 6]);
w.write('1st', [7 8]);
w.write('for', [9 10]);
w.write('bus_a', [11 12]);
w.write('text', {'p', 'q'});
m.close();
[s, names] = recon.toStruct(meld_table(path, 'T'));
expect_same(fieldnames(s)', {'time', 'bus_a', 'm_b_1_', 'm_b_2_', 'x1st', 'xfor', 'bus_a_1', ...
    'text', 'neg'});
expect_same(names, {'time', 'bus.a', 'm/b[1]', 'm/b[2]', '1st', 'for', 'bus_a', 'text', 'neg'});
expect_same(s.bus_a, [1; 2]);
expect_same(s.bus_a_1, [11; 12]);
expect_same(s.neg, [-1; -2]);
expect_same(s.text, {'p'; 'q'});
s = recon.toStruct(meld_table(path, 'T'), 'Variables', {'time', 'for'});
expect_same(fieldnames(s)', {'time', 'xfor'});
end

function to_struct_file()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
recon.save(path, {struct('a', [1; 2]), struct('b', [3; 4; 5])}, 'Name', 'part');
r = recon.openMeld(path);
[s, names] = recon.toStruct(r);
expect_same(names, {'part_1', 'part_2'});
expect_same(s.part_2.b, [3; 4; 5]);
expect_error(@() recon.toStruct(r, 'Variables', {'a'}), 'recon:arguments');
end

function to_matrix()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
s = struct('x', [1; 2; 3], 'Time', [0; 0.5; 1], 'n', int32([4; 5; 6]), 'b', [true; false; true]);
recon.save(path, s, 'Name', 'run');
[values, time, names] = recon.toMatrix(meld_table(path, 'run'));
expect_same(time, [0; 0.5; 1]);
expect_same(names, {'x', 'n', 'b'});
expect_same(values, [1 4 1; 2 5 0; 3 6 1]);
[values, time, names] = recon.toMatrix(meld_table(path, 'run'), 'Time', 'x', 'Variables', {'n'});
expect_same(time, [1; 2; 3]);
expect_same(names, {'n'});
expect_same(values, [4; 5; 6]);
% text is left out, with a warning
m = recon.MeldWriter(path);
w = m.addTable('T');
w.addSignal('time');
w.addSignal('label');
m.finalize();
w.write('time', [0 1]);
w.write('label', {'a', 'b'});
m.close();
[values, ~, names] = expect_warning(@() recon.toMatrix(meld_table(path, 'T')), ...
    'recon:convert:skipped');
expect_same(size(values), [2 0]);
expect_same(names, cell(1, 0));
end

function round_trip()
% matrix → wall → matrix
path = temp_file('.wll');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
time = (0:9)' / 10;
y = [exp(-time), time.^3];
recon.save(path, y, 'Time', time, 'Names', {'decay', 'cube'}, 'Name', 'run');
w = recon.openWall(path);
[values, t, names] = recon.toMatrix(w.table('run'));
expect_same(t, time);
expect_same(values, y);
expect_same(names, {'decay', 'cube'});
end

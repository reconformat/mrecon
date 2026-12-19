% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_convert()
tests = {@struct_of_vectors, @structure_with_time, @mat_file, @to_wall, @types_kept, ...
    @duplicate_names, @metadata_option, @refusals, @timeseries_values, @timetable_values, ...
    @table_values, @to_timetable, @dataset_by_hand, @simulation, @to_dataset};
end

function path = temp_file(ext)
path = [tempname() ext];
end

function need_matlab()
if recon.internal.is_octave()
    skip_test('MATLAB only');
end
end

function need_simulink()
need_matlab();
if isempty(ver('simulink')) || ~license('test', 'Simulink')
    skip_test('needs Simulink');
end
end

function struct_of_vectors()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
s = struct('t', (0:4)', 'x', (10:14)', 'bus', struct('a', 1:5, 'b', struct('c', -(1:5)')), ...
    'short', [7; 8]);
names = recon.save(path, s, 'Name', 'run');
expect_same(names, {'run_1', 'run_2'});
r = recon.openMeld(path);
t = r.table('run_1');
expect_same(t.Variables, {'t', 'x', 'bus.a', 'bus.b.c'});
expect_same(t.data('bus.a'), (1:5)');
expect_same(t.data('bus.b.c'), -(1:5)');
expect_same(r.table('run_2').data('short'), [7; 8]);
end

function structure_with_time()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
s.time = (0:0.5:1)';
s.signals(1).values = [1; 2; 3];
s.signals(1).dimensions = 1;
s.signals(1).label = 'speed';
s.signals(1).blockName = 'model/Speed';
s.signals(2).values = [1 4; 2 5; 3 6];
s.signals(2).dimensions = 2;
s.signals(2).label = '';
s.signals(2).blockName = 'model/Pair';
s.blockName = 'model/To Workspace';
recon.save(path, s);
r = recon.openMeld(path);
expect_same(r.TableNames, {'model/To Workspace'});
t = r.table('model/To Workspace');
expect_same(t.Variables, {'time', 'speed', 'model/Pair[1]', 'model/Pair[2]'});
expect_same(t.data('time'), [0; 0.5; 1]);
expect_same(t.data('model/Pair[2]'), [4; 5; 6]);
expect_same(t.variableMetadata('speed').get('block'), 'model/Speed');
% time last (a matrix signal logged as 2x2xN)
s2.time = (0:2)';
s2.signals.values = reshape(1:12, 2, 2, 3);
s2.signals.dimensions = [2 2];
s2.signals.label = 'm';
recon.save(path, s2, 'Name', 'w');
t = meld_table(path, 'w');
expect_same(t.Variables, {'time', 'm[1,1]', 'm[2,1]', 'm[1,2]', 'm[2,2]'});
expect_same(t.data('m[2,1]'), [2; 6; 10]);
end

function mat_file()
mat = temp_file('.mat');
path = temp_file('.mld');
cleanup = onCleanup(@() cellfun(@delete, {mat, path})); %#ok<NASGU>
time = (0:3)';
x = sin(time);
logged.time = time;
logged.signals.values = cos(time);
logged.signals.dimensions = 1;
logged.signals.label = 'c';
save(mat, 'time', 'x', 'logged', '-v7');
[~, base] = fileparts(mat);
names = recon.save(path, mat);
r = recon.openMeld(path);
expect_same(sort(names), sort({base, 'logged'}));
expect_same(r.table(base).data('x'), sin(time));
expect_same(r.table('logged').data('c'), cos(time));
end

function to_wall()
path = temp_file('.wll');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
s = struct('a', (1:3)', 'b', (4:6)');
recon.save(path, s);
w = recon.openWall(path);
expect_same(w.table('data').data('b'), (4:6)');
% mixed classes: written row by row
s = struct('a', int32([1; 2]), 'b', [0.5; 1.5], 'c', [true; false]);
recon.save(path, s, 'Name', 'mixed');
t = wall_table(path, 'mixed');
expect_same(t.data('a'), [1; 2]);
expect_same(t.data('c'), [true; false]);
% the format option wins over the extension
other = temp_file('.dat');
cleanup2 = onCleanup(@() delete(other)); %#ok<NASGU>
recon.save(other, s, 'Format', 'wall');
r = recon.open(other);
expect_same(r.Format, 'wall');
end

function types_kept()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
s = struct('i', int64([1; -2; 3]), 'f', single([0.5; 1.5; 2.5]), 'b', [true; false; true]);
recon.save(path, s);
t = meld_table(path, 'data');
expect_same(t.data('i'), [1; -2; 3]);
expect_same(t.data('b'), [true; false; true]);
bytes = read_all(path);
% float 32 kept: the column of f holds float 32 markers (202), never widened
expect_true(sum(bytes == 202) >= 3);
end

function duplicate_names()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
s.time = (0:1)';
s.signals(1).values = [1; 2];
s.signals(1).label = 'x';
s.signals(2).values = [3; 4];
s.signals(2).label = 'x';
recon.save(path, s, 'Name', 'd');
t = meld_table(path, 'd');
expect_same(numel(unique(t.Variables)), 3);
end

function metadata_option()
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
recon.save(path, struct('a', [1; 2]), 'Metadata', struct('title', 'x'));
r = recon.openMeld(path);
expect_same(r.Metadata.get('title'), 'x');
end

function refusals()
path = temp_file('.mld');
expect_error(@() recon.save(path, {@sin}), 'recon:convert:unsupported');
expect_error(@() recon.save(path, 'notes.txt'), 'recon:convert:unsupported');
expect_error(@() recon.save(path, struct('a', 1), 'Format', 'csv'), 'recon:arguments');
if exist(path, 'file')
    delete(path);
end
end

function timeseries_values()
need_matlab();
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
a = timeseries((1:4)', (0:3)', 'Name', 'a');
a.DataInfo.Units = 'm';
b = timeseries([(1:4)', (5:8)'], (0:3)', 'Name', 'b');
c = timeseries((1:2)', [0; 10], 'Name', 'c');
recon.save(path, {a, b, c}, 'Name', 'ts');
r = recon.openMeld(path);
expect_same(r.TableNames, {'ts_1', 'ts_2', 'ts_3'});
recon.save(path, a);
t = meld_table(path, 'data');
expect_same(t.Variables, {'time', 'a'});
expect_same(t.variableMetadata('a').get('units'), 'm');
expect_same(t.variableMetadata('time').get('units'), 'seconds');
% complex values: real and imaginary parts
z = timeseries([1 + 2i; 3 - 4i], [0; 1]);
recon.save(path, z, 'Name', 'z');
t = meld_table(path, 'z');
expect_same(t.Variables, {'time', 'z.re', 'z.im'});
expect_same(t.data('z.im'), [2; -4]);
end

function timetable_values()
need_matlab();
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
tt = timetable(seconds([0; 0.5; 1]), [1; 2; 3], [1 2; 3 4; 5 6], ["a"; "b"; "c"], ...
    'VariableNames', {'x', 'pair', 'label'});
tt.Properties.VariableUnits = {'m', 'N', ''};
tt.Properties.VariableDescriptions = {'position', '', ''};
recon.save(path, tt, 'Name', 'tt');
t = meld_table(path, 'tt');
expect_same(t.Variables, {'Time', 'x', 'pair[1]', 'pair[2]', 'label'});
expect_same(t.data('Time'), [0; 0.5; 1]);
expect_same(t.data('pair[2]'), [2; 4; 6]);
expect_same(t.data('label'), {'a'; 'b'; 'c'});
expect_same(t.variableMetadata('x').get('units'), 'm');
expect_same(t.variableMetadata('x').get('desc'), 'position');
% datetime row times: seconds from the first, which goes in the table metadata
dt = timetable(datetime(2026, 1, 1, 0, 0, [0; 1; 3]), [1; 2; 3], 'VariableNames', {'v'});
recon.save(path, dt, 'Name', 'dt');
t = meld_table(path, 'dt');
expect_same(t.data('Time'), [0; 1; 3]);
expect_same(strncmp(t.Metadata.get('start'), '2026-01-01T00:00:00', 19), true);
end

function table_values()
need_matlab();
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
tb = table([1; 2], {'p'; 'q'}, 'VariableNames', {'n', 's'}, 'RowNames', {'r1', 'r2'});
recon.save(path, tb, 'Name', 'tb');
t = meld_table(path, 'tb');
expect_same(t.Variables, {'Row', 'n', 's'});
expect_same(t.data('Row'), {'r1'; 'r2'});
expect_same(t.data('s'), {'p'; 'q'});
end

function to_timetable()
need_matlab();
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
long = repmat('v', 1, 80);
tt = timetable(seconds([0; 1; 2]), [1; 2; 3], int32([4; 5; 6]), [7; 8; 9], ...
    'VariableNames', {'x', 'n', 'y'});
tt.Properties.VariableUnits = {'m', '', 'K'};
recon.save(path, tt, 'Name', 'tt');
back = recon.toTimetable(meld_table(path, 'tt'));
expect_same(back.Properties.RowTimes, seconds([0; 1; 2]));
expect_same(back.Properties.DimensionNames{1}, 'Time');
expect_same(back.Properties.VariableNames, {'x', 'n', 'y'});
expect_same(back.x, [1; 2; 3]);
expect_same(strcmp(back.Properties.VariableUnits, {'m', '', 'K'}), true(1, 3));
% a long name is shortened, the time picked by name
m = recon.MeldWriter(path);
w = m.addTable('l');
w.addSignal('a');
w.addSignal('time');
w.addSignal(long);
m.finalize();
w.write('a', [1 2]);
w.write('time', [0 1]);
w.write(long, [3 4]);
m.close();
back = recon.toTimetable(meld_table(path, 'l'));
expect_same(back.Properties.DimensionNames{1}, 'time');
expect_same(numel(back.Properties.VariableNames), 2);
expect_true(all(cellfun(@numel, back.Properties.VariableNames) <= namelengthmax));
back = recon.toTimetable(meld_table(path, 'l'), 'Time', 'a', 'Variables', {'time'});
expect_same(back.Properties.VariableNames, {'time'});
expect_error(@() recon.toTimetable(meld_table(path, 'l'), 'Time', 'zz'), ...
    'recon:name:unknown');
end

function dataset_by_hand()
need_simulink();
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
fast = timeseries((1:5)', (0:4)' * 0.1);
fast.DataInfo.Units = 'rad/s';
slow = timeseries([1; 2], [0; 0.4]);
s = Simulink.SimulationData.Signal;
s.Name = 'omega';
s.BlockPath = Simulink.SimulationData.BlockPath('model/Motor');
s.PortIndex = 1;
s.Values = fast;
bus = Simulink.SimulationData.Signal;
bus.Name = 'bus';
bus.Values = struct('a', fast, 'inner', struct('b', slow));
unnamed = Simulink.SimulationData.Signal;
unnamed.BlockPath = Simulink.SimulationData.BlockPath('model/Gain');
unnamed.PortIndex = 2;
unnamed.Values = slow;
ds = Simulink.SimulationData.Dataset;
ds.Name = 'logsout';
ds = ds.addElement(s);
ds = ds.addElement(bus);
ds = ds.addElement(unnamed);
recon.save(path, ds);
r = recon.openMeld(path);
expect_same(r.TableNames, {'logsout_1', 'logsout_2'});
t1 = r.table('logsout_1');
expect_same(t1.Variables, {'time', 'omega', 'bus.a'});
expect_same(t1.variableMetadata('omega').get('units'), 'rad/s');
expect_same(t1.variableMetadata('omega').get('block'), 'model/Motor');
expect_same(t1.variableMetadata('omega').get('port'), 1);
expect_same(t1.Metadata.get('source'), 'logsout');
t2 = r.table('logsout_2');
expect_same(t2.Variables, {'time', 'bus.inner.b', 'model/Gain:2'});
end

function simulation()
need_simulink();
model = 'mrecon_test_model';
path = temp_file('.mld');
new_system(model);
cleanup = onCleanup(@() cleanup_model(model, path)); %#ok<NASGU>
add_block('simulink/Sources/Sine Wave', [model '/Sine']);
add_block('simulink/Math Operations/Gain', [model '/Gain'], 'Gain', '2');
add_block('simulink/Sinks/Out1', [model '/Out1']);
add_line(model, 'Sine/1', 'Gain/1');
add_line(model, 'Gain/1', 'Out1/1');
ports = get_param([model '/Sine'], 'PortHandles');
set_param(ports.Outport(1), 'DataLogging', 'on', 'DataLoggingNameMode', 'Custom', ...
    'DataLoggingName', 'sine');
set_param(model, 'StopTime', '1', 'SolverType', 'Fixed-step', 'FixedStep', '0.1', ...
    'SignalLogging', 'on', 'SaveOutput', 'on', 'SaveFormat', 'Dataset', 'ReturnWorkspaceOutputs', 'on');
out = sim(model);
recon.save(path, out);
r = recon.openMeld(path);
expect_same(r.Metadata.get('source'), 'Simulink');
expect_same(r.Metadata.get('model'), model);
expect_true(any(strcmp(r.TableNames, 'logsout')));
expect_true(any(strcmp(r.TableNames, 'yout')));
t = r.table('logsout');
expect_same(t.Variables, {'time', 'sine'});
expect_same(numel(t.data('time')), 11);
y = r.table('yout');
expect_same(y.data(y.Variables{2}), 2 * t.data('sine'));
end

function cleanup_model(model, path)
close_system(model, 0);
if exist(path, 'file')
    delete(path);
end
end

function to_dataset()
need_simulink();
path = temp_file('.mld');
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
recon.save(path, struct('time', [0; 1; 2], 'x', [1; 2; 3], 's', int8([4; 5; 6])), ...
    'Name', 'run', 'Metadata', struct('title', 't'));
r = recon.openMeld(path);
ds = recon.toDataset(r.table('run'));
expect_same(ds.Name, 'run');
expect_same(ds.numElements(), 2);
x = ds.get('x');
expect_same(x.Data, [1; 2; 3]);
expect_same(x.Time, [0; 1; 2]);
ds = recon.toDataset(r);
expect_same(ds.Name, 'recon');
expect_same(ds.numElements(), 2);
end

function b = read_all(path)
fid = fopen(path, 'r');
b = reshape(fread(fid, Inf, '*uint8'), 1, []);
fclose(fid);
end

function t = meld_table(path, name)
r = recon.openMeld(path);
t = r.table(name);
end

function t = wall_table(path, name)
r = recon.openWall(path);
t = r.table(name);
end

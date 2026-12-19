% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_writers()
tests = {@wall_round_trip, @wall_rows_at_once, @wall_readable_while_written, ...
    @wall_refused_row, @value_types, @float32_when_asked, @declarations, @states, ...
    @meld_round_trip, @meld_aliases_share_a_block, @meld_header_rewritten_in_place, ...
    @meld_missing, @meld_refusals, @wall2meld_converts, @rewrite_fixtures};
end

function [w, t, o] = sample_wall(path, varargin)
w = recon.WallWriter(path, 'Metadata', struct('title', 'w'), varargin{:});
t = w.addTable('T', 'Metadata', map('kind', 'c'));
t.addSignal('time');
t.addSignal('x', 'Metadata', struct('units', 'm'));
t.addAlias('y', 'x', 'Transform', 'aff(2,1)');
t.addAlias('z', 'x', 'Transform', ' ');
o = w.addObject('o', 'Metadata', struct('about', 'o'));
end

function wall_round_trip()
path = [tempname() '.wll'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
[w, t, o] = sample_wall(path);
w.finalize();
t.addRow([0 1.5]);
o.addFields(struct('a', 1, 'n', struct('p', 1)));
t.addRow({0.5, 2.5});
t.addRow(struct('x', 3.5, 'time', 1));
o.addFields(map('n', map('q', 2)));
w.close();
r = recon.openWall(path);
expect_same(r.Truncated, false);
expect_same(r.Metadata.get('title'), 'w');
rt = r.table('T');
expect_same(rt.Variables, {'time', 'x', 'y', 'z'});
expect_same(rt.data('time'), [0; 0.5; 1]);
expect_same(rt.data('x'), [1.5; 2.5; 3.5]);
expect_same(rt.data('y'), [4; 6; 8]);
expect_same(rt.data('z'), [1.5; 2.5; 3.5]);
expect_same(rt.transform('z'), '');
expect_same(rt.Metadata.get('kind'), 'c');
expect_same(rt.variableMetadata('x').get('units'), 'm');
expect_same(count(rt.variableMetadata('time')), 0);
f = r.object('o').fields();
expect_same(f.Keys, {'a', 'n'});
n = f.get('n');
expect_same(n.Keys, {'q'});
expect_same(r.object('o').Metadata.get('about'), 'o');
end

function wall_rows_at_once()
% addRows encodes a matrix without a loop over rows; the file is the same as row by row
a = [tempname() '.wll'];
b = [tempname() '.wll'];
cleanup = onCleanup(@() cellfun(@delete, {a, b})); %#ok<NASGU>
values = [(0:999)', sin(0:999)'];
[w, t] = sample_wall(a);
w.finalize();
t.addRows(values);
w.close();
[w, t] = sample_wall(b);
w.finalize();
for r = 1:size(values, 1)
    t.addRow(values(r, :));
end
w.close();
expect_same(read_bytes(a), read_bytes(b));
r = recon.openWall(a);
expect_same(r.table('T').data('x'), values(:, 2));
% integer, logical and Float32 matrices
path = [tempname() '.wll'];
cleanup2 = onCleanup(@() delete(path)); %#ok<NASGU>
w = recon.WallWriter(path);
t = w.addTable('T');
t.addSignal('a');
t.addSignal('b', 'Float32', true);
u = w.addTable('U');
u.addSignal('i');
u.addSignal('j');
v = w.addTable('V');
v.addSignal('p');
w.finalize();
t.addRows([1 0.1; 2 0.2]);
u.addRows(int32([-5 7; 300 -70000]));
v.addRows([true; false]);
t.addRows({3, 0.3});
w.close();
r = recon.openWall(path);
expect_same(r.table('T').data('a'), [1; 2; 3]);
expect_same(r.table('T').data('b'), double(single([0.1; 0.2; 0.3])));
expect_same(r.table('U').data('i'), [-5; 300]);
expect_same(r.table('U').data('j'), [7; -70000]);
expect_same(r.table('V').data('p'), [true; false]);
end

function wall_readable_while_written()
path = [tempname() '.wll'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
[w, t] = sample_wall(path, 'FlushBytes', 0);
w.finalize();
r = recon.openWall(path);
expect_same(r.table('T').RowCount, 0);
t.addRow([0 1]);
t.addRow([1 2]);
expect_same(r.refresh(), 2);
expect_same(r.table('T').data('x'), [1; 2]);
% buffered until flush
[w, t] = sample_wall(path);
w.finalize();
t.addRow([0 1]);
r = recon.openWall(path);
expect_same(r.table('T').RowCount, 0);
w.flush();
expect_same(r.refresh(), 1);
w.close();
end

function wall_refused_row()
% A refused row leaves nothing in the file
path = [tempname() '.wll'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
[w, t] = sample_wall(path);
w.finalize();
t.addRow([0 1]);
expect_error(@() t.addRow([1 2 3]), 'recon:writer:row');
expect_error(@() t.addRow({1, @sin}), 'recon:msgpack:unsupported');
expect_error(@() t.addRow(struct('time', 1)), 'recon:writer:row');
expect_error(@() t.addRow(struct('time', 1, 'x', 2, 'w', 3)), 'recon:writer:row');
expect_error(@() t.addRows(ones(2, 3)), 'recon:writer:row');
t.addRow([1 2]);
w.close();
r = recon.openWall(path);
expect_same(r.table('T').data('x'), [1; 2]);
expect_same(r.Truncated, false);
end

function value_types()
path = [tempname() '.wll'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
w = recon.WallWriter(path);
t = w.addTable('T');
for s = {'d', 'i', 'u', 'b', 's', 'n', 'big'}
    t.addSignal(s{1});
end
w.finalize();
t.addRow({1.5, int8(-3), uint8(200), true, 'text', [], intmax('int64')});
t.addRow({2.5, int8(4), uint8(7), false, '', 1, intmin('int64')});
w.close();
r = recon.openWall(path);
rt = r.table('T');
expect_same(rt.data('d'), [1.5; 2.5]);
expect_same(rt.data('i'), [-3; 4]);
expect_same(rt.data('u'), [200; 7]);   % uint8 as an integer, not as bin
expect_same(rt.data('b'), [true; false]);
expect_same(rt.data('s'), {'text'; ''});
expect_same(rt.data('n'), {[]; 1});
expect_same(rt.data('big'), [intmax('int64'); intmin('int64')]);
end

function float32_when_asked()
% 2.2.2: single is written as float 32 only when the signal asks for it
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
m = recon.MeldWriter(path);
t = m.addTable('T');
t.addSignal('wide');
t.addSignal('narrow', 'Float32', true);
m.finalize();
t.write('wide', single([0.1 0.2]));
t.write('narrow', [0.1 0.2]);
m.close();
bytes = read_bytes(path);
r = recon.openMeld(path);
rt = r.table('T');
expect_same(rt.data('wide'), double(single([0.1; 0.2])));
expect_same(rt.data('narrow'), double(single([0.1; 0.2])));
% the wide column holds float 64 markers, the narrow one float 32
expect_same(sum(bytes == 203) >= 2, true);
expect_same(sum(bytes == 202) >= 2, true);
end

function declarations()
path = [tempname() '.wll'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
w = recon.WallWriter(path);
t = w.addTable('T');
t.addSignal('x');
expect_error(@() t.addSignal('x'), 'recon:writer:name');
expect_error(@() t.addSignal(''), 'recon:writer:name');
expect_error(@() t.addAlias('x', 'x'), 'recon:writer:name');
expect_error(@() t.addAlias('a', 'nothing'), 'recon:writer:alias');
t.addAlias('a', 'x');
expect_error(@() t.addAlias('b', 'a'), 'recon:writer:alias');   % no aliases of aliases
expect_error(@() t.addAlias('c', 'x', 'Transform', 'scale(2)'), 'recon:transform:invalid');
expect_error(@() w.addTable('T'), 'recon:writer:name');
expect_error(@() w.addObject('T'), 'recon:writer:name');   % one namespace (4.1)
expect_error(@() w.addTable('U', 'Metadata', 5), 'recon:writer:metadata');
expect_error(@() t.addSignal('y', 'Colour', 'red'), 'recon:arguments');
w.close();
end

function states()
path = [tempname() '.wll'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
[w, t, o] = sample_wall(path);
expect_error(@() t.addRow([0 1]), 'recon:writer:state');
expect_error(@() o.addFields(struct('a', 1)), 'recon:writer:state');
w.finalize();
expect_error(@() t.addSignal('late'), 'recon:writer:state');
expect_error(@() w.addTable('late'), 'recon:writer:state');
expect_error(@() w.finalize(), 'recon:writer:state');
w.close();
w.close();   % twice is fine
expect_error(@() t.addRow([0 1]), 'recon:writer:state');
% close finalizes a writer that never was
path2 = [tempname() '.wll'];
cleanup2 = onCleanup(@() delete(path2)); %#ok<NASGU>
w = sample_wall(path2);
w.close();
r = recon.openWall(path2);
expect_same(r.TableNames, {'T'});
end

function [m, t, o] = sample_meld(path)
m = recon.MeldWriter(path, 'Metadata', struct('title', 'm'));
t = m.addTable('T', 'Metadata', struct('kind', 'c'));
t.addSignal('time');
t.addSignal('x', 'Metadata', struct('units', 'm'));
t.addAlias('y', 'x', 'Transform', 'inv');
t.addSignal('n');
o = m.addObject('o', 'Metadata', struct('about', 'o'));
end

function meld_round_trip()
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
[m, t, o] = sample_meld(path);
m.finalize();
t.write('time', 0:2);
t.write('x', [1.5; 2.5; 3.5]);
t.write('n', {'a', [], int64(3)});
o.write(struct('a', 1));
m.close();
r = recon.openMeld(path);
expect_same(r.Metadata.get('title'), 'm');
rt = r.table('T');
expect_same(rt.Variables, {'time', 'x', 'n', 'y'});
expect_same(rt.data('time'), [0; 1; 2]);
expect_same(rt.data('x'), [1.5; 2.5; 3.5]);
expect_same(rt.data('y'), [-1.5; -2.5; -3.5]);
expect_same(rt.data('n'), {'a'; []; int64(3)});
expect_same(rt.variableMetadata('x').get('units'), 'm');
expect_same(rt.Metadata.get('kind'), 'c');
expect_same(r.object('o').fields().get('a'), 1);
expect_same(r.object('o').Metadata.get('about'), 'o');
end

function meld_aliases_share_a_block()
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
[m, t, o] = sample_meld(path);
m.finalize();
t.write('time', 0:2);
t.write('x', 1:3);
t.write('n', 1:3);
o.write(struct());
m.close();
h = header_of(path);
toff = h.get('tabs').get('T').get('toff');
expect_same(toff.get('y').get('i'), toff.get('x').get('i'));
expect_same(toff.get('y').get('l'), toff.get('x').get('l'));
expect_same(toff.get('y').get('t'), 'inv');
expect_same(toff.get('x').isKey('t'), false);
expect_same(h.get('comp'), false);
end

function meld_header_rewritten_in_place()
% 9-byte placeholders, then 9-byte uint 64s: the header keeps its length and needs no padding
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
[m, t, o] = sample_meld(path);
m.finalize();
t.write('time', 0:2);
t.write('x', 1:3);
t.write('n', 1:3);
o.write(struct('a', 1));
m.close();
after = read_bytes(path);
len = double(typecast(fliplr(after(15:18)), 'uint32'));
h = header_of(path);
toff = h.get('tabs').get('T').get('toff');
expect_same(double(toff.get('time').get('i')), 18 + len);   % the first block follows at once
end

function meld_missing()
% A signal never written: close refuses, or leaves it as missing data (6.4)
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
[m, t] = sample_meld(path);
m.finalize();
t.write('time', 0:2);
expect_error(@() m.close(), 'recon:writer:missing');
r = recon.openMeld(path);
rt = r.table('T');
expect_true(~rt.isAvailable('time'));   % the header was not rewritten
[m, t] = sample_meld(path);
m.finalize();
t.write('time', 0:2);
m.close('AllowMissing', true);
r = recon.openMeld(path);
rt = r.table('T');
expect_same(rt.data('time'), [0; 1; 2]);
expect_true(~rt.isAvailable('x'));
expect_true(~rt.isAvailable('y'));
expect_true(~r.object('o').isAvailable());
end

function meld_refusals()
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
[m, t, o] = sample_meld(path);
expect_error(@() t.write('time', 1:3), 'recon:writer:state');
m.finalize();
t.write('time', 1:3);
expect_error(@() t.write('time', 1:3), 'recon:writer:written');
expect_error(@() t.write('y', 1:3), 'recon:writer:name');      % aliases are not written
expect_error(@() t.write('x', 1:2), 'recon:writer:length');    % 5.3.4
expect_error(@() t.write('x', ones(2, 2)), 'recon:writer:values');
o.write(struct('a', 1));
expect_error(@() o.write(struct('a', 1)), 'recon:writer:written');
m.close('AllowMissing', true);
end

function wall2meld_converts()
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
h = map('tabs', map('T', map('sigs', {'i', 'f'}, 'als', map('ni', map('s', 'i', 't', 'inv'), ...
    'bad', map('s', 'zz'))), 'U', map('sigs', {'b'})), 'objs', map('o', map()));
bytes = build_wall(h, {map('T', {int64(1), single(0.5)}), map('o', map('a', 1)), ...
    map('T', {int64(-2), single(1.5)}), map('o', map('a', 2, 'b', 3))});
expect_warning(@() recon.wall2meld(bytes, path), 'recon:wall2meld:alias');
r = recon.openMeld(path);
rt = r.table('T');
expect_same(rt.Variables, {'i', 'f', 'ni'});
expect_same(rt.data('i'), [1; -2]);
expect_same(rt.data('ni'), [-1; 2]);
expect_same(rt.data('f'), [0.5; 1.5]);
expect_same(r.table('U').data('b'), zeros(0, 1));
f = r.object('o').fields();
expect_same(f.Keys, {'a', 'b'});
expect_same(f.Values, {2, 3});
% stored types kept: integers as integers, float 32 as float 32
raw = header_of(path).get('tabs').get('T').get('toff');
block = read_bytes(path);
fi = double(raw.get('f').get('i'));
expect_same(block(fi + 2), uint8(202));
end

function rewrite_fixtures()
% Every fixture written again with the writers (walls also through wall2meld) reads back as
% its expected.json
here = fileparts(mfilename('fullpath'));
root = fullfile(here, 'fixtures');
fixtures = read_json(fullfile(root, 'index.json')).get('fixtures');
state = warning('off', 'recon:wall:truncated');
restore = onCleanup(@() warning(state)); %#ok<NASGU>
warning('off', 'recon:wall:corrupt');
for k = 1:numel(fixtures)
    f = fixtures{k};
    if f.get('error', false) || f.isKey('checks') || ~f.isKey('expected')
        continue
    end
    r = recon.open(fullfile(root, f.get('file')));
    if strcmp(r.Format, 'meld') && strcmp(r.Codec, 'bzip2')
        continue
    end
    expected = read_json(fullfile(root, f.get('expected')));
    path = [tempname() '.' r.Format];
    if strcmp(r.Format, 'wall')
        rewrite_wall(r, path);
        expect_fixture(f, expected, canonical(recon.openWall(path)));
        meld = [tempname() '.mld'];
        recon.wall2meld(r, meld);
        c = canonical(recon.openMeld(meld));
        delete(meld);
        expect_fixture(f, retitle(expected, 'meld'), c);
    else
        rewrite_meld(r, path);
        expect_fixture(f, expected, canonical(recon.openMeld(path)));
    end
    delete(path);
end
end

function expect_fixture(f, expected, actual)
try
    expect_canonical(expected, actual);
catch e
    error('tests:fixture', '%s: %s', f.get('name'), e.message);
end
end

function c = retitle(c, format)
values = c.Values;
values{strcmp(c.Keys, 'format')} = format;
c = recon.msgpack.Map(c.Keys, values);
end

function rewrite_wall(r, path)
w = recon.WallWriter(path, 'Metadata', r.Metadata);
writers = cell(1, numel(r.TableNames));
for k = 1:numel(r.TableNames)
    t = r.table(r.TableNames{k});
    tw = w.addTable(t.Name, 'Metadata', t.Metadata);
    for s = t.Signals
        tw.addSignal(s{1}, 'Metadata', t.variableMetadata(s{1}));
    end
    for a = t.Aliases
        tw.addAlias(a{1}, t.aliasOf(a{1}), 'Transform', t.transform(a{1}), ...
            'Metadata', t.variableMetadata(a{1}));
    end
    writers{k} = tw;
end
objects = cell(1, numel(r.ObjectNames));
for k = 1:numel(r.ObjectNames)
    o = r.object(r.ObjectNames{k});
    objects{k} = w.addObject(o.Name, 'Metadata', o.Metadata);
end
w.finalize();
for k = 1:numel(r.TableNames)
    t = r.table(r.TableNames{k});
    columns = cell(1, numel(t.Signals));
    for j = 1:numel(t.Signals)
        c = raw(t, t.Signals{j});
        if ~iscell(c)
            c = num2cell(c);
        end
        columns{j} = reshape(c, [], 1);
    end
    for row = 1:t.RowCount
        writers{k}.addRow(cellfun(@(c) c{row}, columns, 'UniformOutput', false));
    end
end
for k = 1:numel(objects)
    fields = r.object(r.ObjectNames{k}).fields();
    if count(fields) > 0
        objects{k}.addFields(fields);
    end
end
w.close();
end

function rewrite_meld(r, path)
% A meld does not say which variables are aliases: each is written as a signal
m = recon.MeldWriter(path, 'Metadata', r.Metadata);
writers = cell(1, numel(r.TableNames));
for k = 1:numel(r.TableNames)
    t = r.table(r.TableNames{k});
    tw = m.addTable(t.Name, 'Metadata', t.Metadata);
    for v = t.Variables
        tw.addSignal(v{1}, 'Metadata', t.variableMetadata(v{1}));
    end
    writers{k} = tw;
end
objects = cell(1, numel(r.ObjectNames));
for k = 1:numel(r.ObjectNames)
    o = r.object(r.ObjectNames{k});
    objects{k} = m.addObject(o.Name, 'Metadata', o.Metadata);
end
m.finalize();
for k = 1:numel(r.TableNames)
    t = r.table(r.TableNames{k});
    for v = t.Variables
        writers{k}.write(v{1}, t.data(v{1}));
    end
end
for k = 1:numel(objects)
    objects{k}.write(r.object(r.ObjectNames{k}).fields());
end
m.close();
end

function h = header_of(path)
b = read_bytes(path);
len = double(typecast(fliplr(b(15:18)), 'uint32'));
h = recon.msgpack.decode(b(19:18 + len));
end

function b = read_bytes(path)
fid = fopen(path, 'r');
b = reshape(fread(fid, Inf, '*uint8'), 1, []);
fclose(fid);
end

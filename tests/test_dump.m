% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_dump()
tests = {@dumps_every_fixture, @prints_utf8, @int64_exact, @writes_a_scenario, ...
    @cli_status};
end

function dumps_every_fixture()
% recon.dump's JSON, parsed back, is every fixture's expected.json (bzip2 data and the
% fixtures checked by checks.json excepted)
here = fileparts(mfilename('fullpath'));
root = fullfile(here, 'fixtures');
index = read_json(fullfile(root, 'index.json'));
fixtures = index.get('fixtures');
state = warning('off', 'recon:wall:truncated');
restore = onCleanup(@() warning(state)); %#ok<NASGU>
warning('off', 'recon:wall:corrupt');
warning('off', 'recon:transform:invalid');
n = 0;
for k = 1:numel(fixtures)
    f = fixtures{k};
    if f.get('error', false) || f.isKey('checks') || ~f.isKey('expected')
        continue
    end
    file = fullfile(root, f.get('file'));
    r = recon.open(file);
    if strcmp(r.Format, 'meld') && strcmp(r.Codec, 'bzip2')
        continue
    end
    expect_canonical(read_json(fullfile(root, f.get('expected'))), parse(recon.dump(file)));
    n = n + 1;
end
expect_true(n > 10);
end

function prints_utf8()
path = [tempname() '.mld'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
m = recon.MeldWriter(path, 'Metadata', map('name', recon.internal.utf8_decode(uint8([195 169]))));
m.finalize();
m.close();
bytes = recon.dump(path);
expect_same(class(bytes), 'uint8');
expect_true(~isempty(strfind(char(bytes), char([34 195 169 34])))); %#ok<STREMP>
end

function int64_exact()
path = [tempname() '.wll'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
w = recon.WallWriter(path);
t = w.addTable('T');
t.addSignal('u');
t.addSignal('i');
w.finalize();
t.addRow({intmax('uint64'), intmin('int64')});
w.close();
text = char(recon.dump(path));
expect_true(~isempty(strfind(text, '[18446744073709551615]'))); %#ok<STREMP>
expect_true(~isempty(strfind(text, '[-9223372036854775808]'))); %#ok<STREMP>
end

function writes_a_scenario()
% recon-write: the read/write matrix's scenarios (as recon-spec's tools/matrix.py writes them)
spath = [tempname() '.msgpack'];
signals = {map('name', 'time', 'type', 'float32', 'metadata', map('units', 's')), ...
    map('name', 'n', 'type', 'int'), map('name', 's', 'type', 'string')};
table = map('name', 'T', 'signals', signals, ...
    'aliases', {map('name', 'm', 'of', 'n', 'transform', 'inv')}, ...
    'rows', {{0, int64(1), 'a'}, {0.5, intmax('uint64'), 'b'}});
object = map('name', 'O', 'fields', {map('a', int64(1)), map('a', int64(2), 'b', 'x')});
s = map('metadata', map('title', 's'), 'tables', {table}, 'objects', {object});
fid = fopen(spath, 'w');
fwrite(fid, recon.msgpack.encode(s), 'uint8');
fclose(fid);
for ext = {'.wll', '.mld'}
    path = [tempname() ext{1}];
    recon.internal.write_scenario(spath, path);
    r = recon.open(path);
    t = r.table('T');
    expect_same(t.variableMetadata('time').get('units'), 's');
    expect_same(t.data('time'), [0; 0.5]);
    expect_same(t.data('n'), [uint64(1); intmax('uint64')]);
    expect_same(t.data('s'), {'a'; 'b'});
    o = r.object('O');
    fields = o.fields();
    expect_same(fields.get('a'), int64(2));
    expect_same(fields.get('b'), 'x');
    delete(path);
end
delete(spath);
end

function cli_status()
expect_same(recon.internal.cli('nothing'), 1);
expect_same(recon.internal.cli('write', [tempname() '.msgpack'], [tempname() '.mld']), 1);
end

function v = parse(bytes)
path = [tempname() '.json'];
cleanup = onCleanup(@() delete(path)); %#ok<NASGU>
fid = fopen(path, 'w');
fwrite(fid, bytes, 'uint8');
fclose(fid);
v = read_json(path);
end

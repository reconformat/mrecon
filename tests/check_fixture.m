% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function check_fixture(name, location)
%CHECK_FIXTURE  Reads one of recon-spec's fixtures and checks it against index.json.
%   check_fixture(NAME) reads tests/fixtures/<file>; check_fixture(NAME, BASE) reads BASE
%   followed by the file's path (a URL, for the HTTP tests).
here = fileparts(mfilename('fullpath'));
root = fullfile(here, 'fixtures');
index = read_json(fullfile(root, 'index.json'));
fixtures = index.get('fixtures');
f = [];
for k = 1:numel(fixtures)
    if strcmp(fixtures{k}.get('name'), name)
        f = fixtures{k};
    end
end
if nargin < 2
    file = fullfile(root, f.get('file'));
else
    file = [location f.get('file')];
end
if f.get('error', false) && f.get('data_only', false)
    % 7.4, 7.5: the header opens, the data is refused, and so is a dump
    r = recon.open(file);
    t = r.table(r.TableNames{1});
    expect_error(@() t.data(t.Variables{1}), 'recon:data:codec');
    expect_error(@() recon.dump(file), 'recon:data:codec');
    return
elseif f.get('error', false)
    expect_error(@() recon.open(file), 'recon:format:identifier');
    return
end
state = warning('off', 'recon:wall:truncated');
restore = onCleanup(@() warning(state)); %#ok<NASGU>
warning('off', 'recon:wall:corrupt');
r = recon.open(file);
if strcmp(r.Format, 'wall')
    expect_same(r.Truncated, f.get('truncated', false));
    if ~f.get('corrupt', false)
        expect_same(r.Corrupt, false);
    end
end
if strcmp(r.Format, 'meld') && strcmp(r.Codec, 'bzip2')
    % D9, 7.6: names and metadata are readable, bzip2 data is refused (7.4)
    expected = read_json(fullfile(root, f.get('expected')));
    expect_canonical(strip(expected), canonical(r, false));
    t = r.table(r.TableNames{1});
    expect_error(@() t.data(t.Variables{1}), 'recon:data:compressed');
    return
end
if f.isKey('checks')
    checks = read_json(fullfile(root, f.get('checks')));
    expect_checks(checks, r);
else
    expect_canonical(read_json(fullfile(root, f.get('expected'))), canonical(r));
end
end

function m = strip(m)
% The canonical form without values and object fields
if isa(m, 'recon.msgpack.Map')
    keys = m.Keys;
    values = m.Values;
    keep = ~strcmp(keys, 'values') & ~strcmp(keys, 'fields');
    values = cellfun(@strip, values(keep), 'UniformOutput', false);
    m = recon.msgpack.Map(keys(keep), values);
end
end

function expect_checks(checks, r)
% recon-spec's compare_checks: sampled checks for files too large for a full expected.json
expect_canonical(checks.get('format'), r.Format);
expect_canonical(checks.get('metadata'), r.Metadata);
expect_canonical(checks.get('objects'), canonical_objects(r));
tables = checks.get('tables');
expect_same(sort(tables.Keys), sort(r.TableNames));
for k = 1:count(tables)
    tc = tables.Values{k};
    t = r.table(tables.Keys{k});
    expect_same(numel(t.Variables), double(tc.get('variable_count')));
    samples = tc.get('samples');
    for j = 1:count(samples)
        v = samples.Keys{j};
        s = samples.Values{j};
        values = t.data(v);
        rows = tc.get('row_count');
        if ~isempty(rows)
            expect_same(numel(values), double(rows));
        end
        expect_canonical(s.get('metadata'), t.variableMetadata(v));
        expect_canonical(s.get('first'), values(1:min(3, end)));
        expect_canonical(s.get('last'), values(max(1, end - 2):end));
    end
end
end

function objects = canonical_objects(r)
c = canonical_of_objects(r);
objects = c;
end

function m = canonical_of_objects(r)
values = cell(1, numel(r.ObjectNames));
for k = 1:numel(r.ObjectNames)
    o = r.object(r.ObjectNames{k});
    values{k} = recon.msgpack.Map({'metadata', 'fields'}, {o.Metadata, o.fields()});
end
m = recon.msgpack.Map(r.ObjectNames, values);
end

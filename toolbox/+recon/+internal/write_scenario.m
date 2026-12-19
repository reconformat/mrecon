function write_scenario(scenario, out)
%WRITE_SCENARIO  Writes a recon-spec read/write matrix scenario (matrix/README.md).
%   write_scenario(SCENARIO, OUT): SCENARIO is the path of the scenario's msgpack, OUT the file
%   to write, a wall if it ends in .wll and otherwise a meld. Not public API: the matrix runs it
%   through tools/recon-write.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

fid = fopen(scenario, 'r');
if fid < 0
    error('recon:writer:open', 'Cannot read %s', scenario);
end
bytes = reshape(fread(fid, Inf, '*uint8'), 1, []);
fclose(fid);
s = recon.msgpack.decode(bytes);
tables = s.get('tables', {});
objects = s.get('objects', {});
wall = numel(out) >= 4 && strcmpi(out(end - 3:end), '.wll');
if wall
    f = recon.WallWriter(out, 'Metadata', s.get('metadata', []));
else
    f = recon.MeldWriter(out, 'Metadata', s.get('metadata', []));
end
tws = cell(1, numel(tables));
for k = 1:numel(tables)
    t = tables{k};
    tws{k} = f.addTable(t.get('name'), 'Metadata', t.get('metadata', []));
    signals = t.get('signals');
    for j = 1:numel(signals)
        v = signals{j};
        tws{k}.addSignal(v.get('name'), 'Metadata', v.get('metadata', []), ...
            'Float32', strcmp(v.get('type'), 'float32'));
    end
    aliases = t.get('aliases', {});
    for j = 1:numel(aliases)
        a = aliases{j};
        tws{k}.addAlias(a.get('name'), a.get('of'), 'Transform', a.get('transform', []), ...
            'Metadata', a.get('metadata', []));
    end
end
ows = cell(1, numel(objects));
for k = 1:numel(objects)
    o = objects{k};
    ows{k} = f.addObject(o.get('name'), 'Metadata', o.get('metadata', []));
end
f.finalize();
for k = 1:numel(tables)
    t = tables{k};
    signals = t.get('signals');
    rows = t.get('rows', {});
    if wall
        for r = 1:numel(rows)
            row = rows{r};
            for j = 1:numel(signals)
                row{j} = typed(row{j}, signals{j}.get('type'));
            end
            tws{k}.addRow(row);
        end
    else
        for j = 1:numel(signals)
            type = signals{j}.get('type');
            values = cell(1, numel(rows));
            for r = 1:numel(rows)
                values{r} = typed(rows{r}{j}, type);
            end
            tws{k}.write(signals{j}.get('name'), column(values, type));
        end
    end
end
for k = 1:numel(objects)
    entries = objects{k}.get('fields', {});
    if wall
        for e = 1:numel(entries)
            ows{k}.addFields(entries{e});
        end
    else
        keys = cell(1, 0);
        values = cell(1, 0);
        for e = 1:numel(entries)
            keys = [keys, entries{e}.Keys]; %#ok<AGROW>
            values = [values, entries{e}.Values]; %#ok<AGROW>
        end
        ows{k}.write(recon.msgpack.Map(keys, values));   % a repeated key: its last value
    end
end
f.close();
end

function v = typed(v, type)
switch type
    case {'float64', 'float32'}
        v = double(v);
    case 'int'
        if ~isinteger(v)
            v = int64(v);
        end
    case 'bool'
        v = logical(v);
    case 'string'
        v = char(v);
end
end

function c = column(values, type)
if any(strcmp(type, {'float64', 'float32', 'bool'}))
    if isempty(values)
        c = zeros(1, 0);
        if strcmp(type, 'bool')
            c = false(1, 0);
        end
    else
        c = [values{:}];
    end
elseif strcmp(type, 'int')
    if isempty(values)
        c = zeros(1, 0, 'int64');
    else
        c = cellfun(@int64, values);   % int64 throughout: no value is rounded
        big = cellfun(@(x) isa(x, 'uint64') && x > intmax('int64'), values);
        if any(big)
            c = values;   % beyond int64: value by value
        end
    end
else
    c = values;
end
end

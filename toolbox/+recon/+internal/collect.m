function [tables, fmeta] = collect(x, name, time, names)
%COLLECT  The recon tables in a MATLAB or Octave value (what recon.save writes).
%   [TABLES, FMETA] = collect(X, NAME). TABLES is a cell of structs with fields name, names (1xN
%   cell), columns (1xN cell of column vectors or cells), vmeta (1xN cell of recon.msgpack.Map or
%   []) and tmeta (recon.msgpack.Map or []); FMETA is file metadata ([] for none). X is a
%   Simulink.SimulationOutput, a Simulink.SimulationData.Dataset, a timeseries, a timetable, a
%   table, a struct ("structure with time", a struct of vectors, or a struct of any of these, as
%   load gives), a numeric or logical matrix (a row per sample), or a cell of these. NAME names
%   the tables when X does not. For a matrix X, TIME (optional) is its time vector and NAMES
%   (optional) the names of its columns.
%   Not public API: use recon.save.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

fmeta = [];
if nargin < 3
    time = [];
end
if nargin < 4
    names = {};
end
if ~isempty(names) && ~(is_matrix(x) && ~isempty(x))
    error('recon:arguments', 'Names are for the columns of a matrix');
end
if ~isempty(time)
    if ~is_matrix(x) || ~(isnumeric(time) || islogical(time)) || ~isvector(time)
        error('recon:arguments', 'Time is a vector, for the rows of a matrix');
    end
    time = reshape(double(time), [], 1);
    if size(x, 1) ~= numel(time) && size(x, 2) == numel(time)
        x = x.';   % a column per sample
    end
    if size(x, 1) ~= numel(time)
        error('recon:convert:length', 'The matrix has %d rows, the time %d values', ...
            size(x, 1), numel(time));
    end
end
if is_matrix(x)
    tables = {matrix_table(x, name, time, names)};
elseif isa(x, 'Simulink.SimulationOutput')
    [tables, fmeta] = simulation_output(x);
else
    tables = tables_of(x, name);
end
tables = unique_table_names(tables);
end

function tables = tables_of(x, name)
if isa(x, 'Simulink.SimulationData.Dataset')
    tables = dataset(x, name);
elseif isa(x, 'timetable')
    tables = {timetable_table(x, name)};
elseif isa(x, 'table')
    tables = {table_table(x, name)};
elseif isa(x, 'timeseries') || has_values(x)
    leaves = leaves_of(x, own_name(x, name), empty_meta());
    tables = group(leaves, name, []);
elseif isstruct(x) && isscalar(x) && isfield(x, 'signals') && isfield(x, 'time')
    tables = structure_with_time(x, name);
elseif isstruct(x) && isscalar(x)
    tables = struct_tables(x, name);
elseif is_matrix(x)
    tables = {matrix_table(x, name, [], {})};
elseif iscell(x)
    tables = {};
    for k = 1:numel(x)
        tables = [tables, tables_of(x{k}, sprintf('%s_%d', name, k))]; %#ok<AGROW>
    end
else
    error('recon:convert:unsupported', 'Cannot convert a %s (%s) to recon tables', ...
        class(x), name);
end
end

% ---------------------------------------------------------------------------------------------
% Simulink

function [tables, fmeta] = simulation_output(out)
names = out.who;
if ischar(names)
    names = {names};
end
tout = [];
if any(strcmp(names, 'tout'))
    tout = out.get('tout');
end
tables = {};
for k = 1:numel(names)
    n = names{k};
    if strcmp(n, 'tout')
        continue
    end
    v = out.get(n);
    if (isnumeric(v) || islogical(v)) && ~isempty(tout) && size(v, 1) == numel(tout)
        % yout/xout in array format: one column per output or state, sampled at tout
        leaf = make_leaf(n, tout, v, empty_meta());
        tables = [tables, group({leaf}, n, [])]; %#ok<AGROW>
    elseif isnumeric(v) || islogical(v) || ischar(v)
        continue   % a value with no time base, such as a scalar logged to the workspace
    else
        try
            tables = [tables, tables_of(v, n)]; %#ok<AGROW>
        catch e
            if ~strcmp(e.identifier, 'recon:convert:unsupported')
                rethrow(e);
            end
            warning('recon:convert:skipped', 'Left out %s: %s', n, e.message);
        end
    end
end
if isempty(tables) && ~isempty(tout)
    tables = group({make_leaf('tout', [], tout, empty_meta())}, 'tout', []);
end
fmeta = simulation_metadata(out);
end

function m = simulation_metadata(out)
keys = {'source'};
values = {'Simulink'};
try
    md = out.SimulationMetadata;
    info = md.ModelInfo;
    keys{end + 1} = 'model';
    values{end + 1} = char(info.ModelName);
    more = {'model_version', 'simulation_mode', 'start_time', 'stop_time', 'solver'};
    got = {@() char(info.ModelVersion), @() char(info.SimulationMode), ...
        @() double(info.StartTime), @() double(info.StopTime), ...
        @() char(info.SolverInfo.Solver)};
    for k = 1:numel(more)
        try
            v = got{k}();
            keys{end + 1} = more{k}; %#ok<AGROW>
            values{end + 1} = v; %#ok<AGROW>
        catch
            % a release without this field
        end
    end
catch
    % SimulationMetadata is missing when the output was built by hand
end
try
    message = out.ErrorMessage;
    if ~isempty(message)
        keys{end + 1} = 'error';
        values{end + 1} = char(message);
    end
catch
end
m = recon.msgpack.Map(keys, values);
end

function tables = dataset(ds, name)
if ~isempty(ds.Name)
    name = char(ds.Name);
end
leaves = {};
for k = 1:ds.numElements()
    el = ds.getElement(k);
    leaves = [leaves, leaves_of(el, element_name(el, k), empty_meta())]; %#ok<AGROW>
end
tables = group(leaves, name, recon.msgpack.Map({'source'}, {name}));
end

function tf = has_values(x)
% Simulink.SimulationData.Signal, State, DataStoreMemory and the like hold their data in Values
tf = isobject(x) && isscalar(x) && isprop(x, 'Values');
end

function n = own_name(x, default)
% A time series' or signal's own name; a timeseries is "unnamed" until named
n = '';
if isobject(x) && isscalar(x) && isprop(x, 'Name')
    n = char(x.Name);
end
if isempty(n) || (isa(x, 'timeseries') && strcmp(n, 'unnamed'))
    n = default;
end
end

function n = element_name(el, k)
n = own_name(el, '');
if isempty(n) && has_values(el) && isprop(el, 'BlockPath')
    try
        bp = el.BlockPath;
        n = char(bp.getBlock(bp.getLength()));
        if isprop(el, 'PortIndex') && ~isempty(el.PortIndex)
            n = sprintf('%s:%d', n, el.PortIndex);
        end
    catch
        n = '';
    end
end
if isempty(n)
    n = sprintf('signal_%d', k);
end
end

function leaves = leaves_of(x, name, meta)
% The time series in X as leaves: name, time (a column, or [] for none), data (rows by
% columns), dims (the size of one sample) and meta (a Map)
if has_values(x)
    meta = with_signal_meta(x, meta);
    leaves = leaves_of(x.Values, name, meta);
elseif isa(x, 'timeseries')
    leaves = {};
    if numel(x) > 1
        for k = 1:numel(x)
            leaves = [leaves, leaves_of(x(k), sprintf('%s(%d)', name, k), meta)]; %#ok<AGROW>
        end
        return
    end
    data = x.Data;
    n = numel(x.Time);
    if ~x.IsTimeFirst && n > 0
        % time is the last dimension: move it to the first
        data = permute(data, [ndims(data), 1:ndims(data) - 1]);
    end
    meta = with_entry(meta, 'units', units_text(x.DataInfo.Units));
    leaves = {make_leaf(name, reshape(double(x.Time), [], 1), data, meta)};
    leaves{1}.timeUnits = units_text(x.TimeInfo.Units);
elseif isa(x, 'timetable')
    t = timetable_table(x, name);
    leaves = cell(1, numel(t.names) - 1);
    for k = 2:numel(t.names)
        leaves{k - 1} = struct('name', [name '.' t.names{k}], 'time', t.columns{1}, ...
            'columns', {t.columns(k)}, 'names', {{[name '.' t.names{k}]}}, ...
            'vmeta', {t.vmeta(k)}, 'timeUnits', '');
    end
elseif isstruct(x)
    % a bus: each field, named NAME.FIELD (and NAME(K).FIELD for an array of buses)
    leaves = {};
    fields = fieldnames(x);
    for i = 1:numel(x)
        prefix = name;
        if numel(x) > 1
            prefix = sprintf('%s(%d)', name, i);
        end
        for f = 1:numel(fields)
            leaves = [leaves, leaves_of(x(i).(fields{f}), [prefix '.' fields{f}], meta)]; %#ok<AGROW>
        end
    end
elseif isnumeric(x) || islogical(x)
    leaves = {make_leaf(name, [], x, meta)};
else
    leaves = {};
    warning('recon:convert:skipped', 'Left out %s: a %s', name, class(x));
end
end

function meta = with_signal_meta(x, meta)
try
    if isprop(x, 'BlockPath')
        bp = x.BlockPath;
        parts = cell(1, bp.getLength());
        for k = 1:numel(parts)
            parts{k} = char(bp.getBlock(k));
        end
        if ~isempty(parts)
            meta = with_entry(meta, 'block', strjoin(parts, '|'));
        end
    end
    if isprop(x, 'PortIndex') && ~isempty(x.PortIndex)
        meta = with_entry(meta, 'port', double(x.PortIndex));
    end
catch
    % a hand-made signal without a usable block path
end
end

function text = units_text(u)
% DataInfo.Units: text, or a Simulink.SimulationData.Unit
text = '';
if ischar(u) || isa(u, 'string')
    text = char(u);
elseif isobject(u) && isprop(u, 'Name')
    text = char(u.Name);
end
end

% ---------------------------------------------------------------------------------------------
% "Structure with time" and "Structure" (To Workspace, root outports)

function tables = structure_with_time(s, name)
if isfield(s, 'blockName') && ~isempty(s.blockName)
    name = char(s.blockName);
end
time = reshape(double(s.time), [], 1);
leaves = {};
for k = 1:numel(s.signals)
    sig = s.signals(k);
    n = '';
    if isfield(sig, 'label') && ~isempty(sig.label)
        n = char(sig.label);
    elseif isfield(sig, 'blockName') && ~isempty(sig.blockName)
        n = char(sig.blockName);
    end
    if isempty(n) || any(strcmp(n, cellfun(@(l) l.name, leaves, 'UniformOutput', false)))
        n = sprintf('%s_%d', name, k);
    end
    values = sig.values;
    rows = size(values, 1);
    if ndims(values) > 2 || (~isempty(time) && rows ~= numel(time) ...
            && size(values, ndims(values)) == numel(time))
        values = permute(values, [ndims(values), 1:ndims(values) - 1]);   % time last
    end
    meta = empty_meta();
    if isfield(sig, 'blockName') && ~isempty(sig.blockName)
        meta = with_entry(meta, 'block', char(sig.blockName));
    end
    leaves{end + 1} = make_leaf(n, time, values, meta); %#ok<AGROW>
end
tables = group(leaves, name, []);
end

% ---------------------------------------------------------------------------------------------
% timetable and table

function t = timetable_table(tt, name)
rt = tt.Properties.RowTimes;
tmeta = empty_meta();
if isa(rt, 'datetime')
    if ~isempty(rt)
        tmeta = with_entry(tmeta, 'start', iso(rt(1)));
        time = seconds(rt - rt(1));
    else
        time = zeros(0, 1);
    end
    if ~isempty(rt.TimeZone)
        tmeta = with_entry(tmeta, 'time_zone', char(rt.TimeZone));
    end
    timeUnits = 's';
else
    time = seconds(rt);
    timeUnits = 's';
end
dim = tt.Properties.DimensionNames{1};
t = struct('name', name, 'names', {{dim}}, 'columns', {{reshape(time, [], 1)}}, ...
    'vmeta', {{map_or_empty(with_entry(empty_meta(), 'units', timeUnits))}}, ...
    'tmeta', map_or_empty(tmeta));
t = add_variables(t, tt);
end

function t = table_table(tb, name)
t = struct('name', name, 'names', {cell(1, 0)}, 'columns', {cell(1, 0)}, ...
    'vmeta', {cell(1, 0)}, 'tmeta', []);
rows = tb.Properties.RowNames;
if ~isempty(rows)
    t.names{1} = tb.Properties.DimensionNames{1};
    t.columns{1} = reshape(rows, [], 1);
    t.vmeta{1} = [];
end
t = add_variables(t, tb);
end

function t = add_variables(t, tb)
props = tb.Properties;
names = props.VariableNames;
for k = 1:numel(names)
    meta = empty_meta();
    if ~isempty(props.VariableUnits)
        meta = with_entry(meta, 'units', char(props.VariableUnits{k}));
    end
    if ~isempty(props.VariableDescriptions)
        meta = with_entry(meta, 'desc', char(props.VariableDescriptions{k}));
    end
    v = tb.(names{k});
    [cols, sub] = variable_columns(v, names{k});
    for j = 1:numel(cols)
        t.names{end + 1} = sub{j};
        t.columns{end + 1} = cols{j};
        t.vmeta{end + 1} = map_or_empty(meta);
    end
end
end

function [cols, names] = variable_columns(v, name)
% A table variable as columns: several for a matrix variable (NAME[K])
if isa(v, 'string') || isa(v, 'categorical')
    v = cellstr(v);
elseif isa(v, 'datetime')
    v = arrayfun(@iso, v, 'UniformOutput', false);
elseif isa(v, 'duration')
    v = seconds(v);
end
if ~(isnumeric(v) || islogical(v) || iscell(v))
    try
        v = double(v);
    catch
        warning('recon:convert:skipped', 'Left out %s: a %s', name, class(v));
        cols = {};
        names = {};
        return
    end
end
n = size(v, 1);
v = reshape(v, n, []);
if ~iscell(v) && ~isreal(v)
    [cols, names] = split(real(v), name, size(v, 2));
    [ci, ni] = split(imag(v), [name '.im'], size(v, 2));
    names = strcat(names, '.re');
    cols = [cols, ci];
    names = [names, ni];
    return
end
[cols, names] = split(v, name, size(v, 2));
end

function [cols, names] = split(v, name, k)
if k == 1
    cols = {v};
    names = {name};
    return
end
cols = cell(1, k);
names = cell(1, k);
for j = 1:k
    cols{j} = v(:, j);
    names{j} = sprintf('%s[%d]', name, j);
end
end

function s = iso(d)
d.Format = 'yyyy-MM-dd''T''HH:mm:ss.SSSSSSSSS';
s = char(d);
end

% ---------------------------------------------------------------------------------------------
% structs of vectors

function tables = struct_tables(s, name)
% Fields that are vectors or matrices (a row per sample), and structs of them, go into tables
% by length; other fields (time series, timetables, ...) are converted under their own names,
% as load's struct of variables. A field named time, Time or t that is a vector comes first in
% its table, and a matrix with a column (not a row) per one of its samples is transposed.
fields = fieldnames(s);
timeField = '';
for candidate = {'time', 'Time', 't'}
    if isfield(s, candidate{1}) && is_vector(s.(candidate{1}))
        timeField = candidate{1};
        break
    end
end
n = -1;
if ~isempty(timeField)
    n = numel(s.(timeField));
    fields = [{timeField}; fields(~strcmp(fields, timeField))];
end
plain = {};
tables = {};
for k = 1:numel(fields)
    v = s.(fields{k});
    if is_plain(v)
        plain = [plain, plain_leaves(v, fields{k}, n)]; %#ok<AGROW>
    else
        tables = [tables, tables_of(v, fields{k})]; %#ok<AGROW>
    end
end
if ~isempty(plain)
    tables = [group(plain, name, []), tables];
end
end

function tf = is_matrix(v)
tf = (isnumeric(v) || islogical(v)) && ~isobject(v) && ndims(v) == 2;
end

function tf = is_vector(v)
tf = is_matrix(v) && (isvector(v) || isempty(v));
end

function t = matrix_table(x, name, time, names)
% A matrix as a table: its columns, after the time if there is one
if isvector(x) && isempty(time)
    x = reshape(x, [], 1);
end
leaf = make_leaf(name, [], x, empty_meta());
if ~isempty(names)
    names = cellstr(names);
    if numel(names) ~= numel(leaf.names) || ~isreal(x)
        error('recon:arguments', '%d names for %d columns', numel(names), size(x, 2));
    end
    leaf.names = reshape(names, 1, []);
elseif numel(leaf.names) == 1 && size(x, 2) == 1
    leaf.names = {name};
end
leaf.time = time;
if ~isempty(time)
    leaf.timeUnits = '';
end
t = group({leaf}, name, []);
t = t{1};
end

function tf = is_plain(v)
if isnumeric(v) || islogical(v)
    tf = is_matrix(v);
elseif isstruct(v) && isscalar(v)
    fields = fieldnames(v);
    tf = ~isempty(fields) && ~(isfield(v, 'signals') && isfield(v, 'time'));
    for k = 1:numel(fields)
        tf = tf && is_plain(v.(fields{k}));
    end
else
    tf = false;
end
end

function leaves = plain_leaves(v, name, n)
if isstruct(v)
    leaves = {};
    fields = fieldnames(v);
    for k = 1:numel(fields)
        leaves = [leaves, plain_leaves(v.(fields{k}), [name '.' fields{k}], n)]; %#ok<AGROW>
    end
elseif isvector(v) || isempty(v)
    leaves = {make_leaf(name, [], reshape(v, [], 1), empty_meta())};
else
    if size(v, 1) ~= n && size(v, 2) == n
        v = v.';
    end
    leaves = {make_leaf(name, [], v, empty_meta())};
end
end

% ---------------------------------------------------------------------------------------------
% leaves into tables

function leaf = make_leaf(name, time, data, meta)
% A leaf: its data as columns (one per element of a sample), with their names
n = size(data, 1);
dims = size(data);
dims = dims(2:end);
if ~(isnumeric(data) || islogical(data))
    try
        data = double(data);   % enumerations, fixed point
    catch
        error('recon:convert:unsupported', 'Cannot convert %s, a %s', name, class(data));
    end
end
data = reshape(data, n, []);
k = size(data, 2);
cols = cell(1, k);
names = cell(1, k);
for j = 1:k
    cols{j} = data(:, j);
    names{j} = subscripted(name, dims, j);
end
if ~isreal(data)
    re = cellfun(@real, cols, 'UniformOutput', false);
    im = cellfun(@imag, cols, 'UniformOutput', false);
    cols = [re, im];
    names = [strcat(names, '.re'), strcat(names, '.im')];
end
leaf = struct('name', name, 'time', time, 'columns', {cols}, 'names', {names}, ...
    'vmeta', {repmat({map_or_empty(meta)}, 1, numel(cols))}, 'timeUnits', '');
end

function n = subscripted(name, dims, j)
if prod(dims) == 1
    n = name;
elseif sum(dims > 1) <= 1
    n = sprintf('%s[%d]', name, j);
else
    sub = cell(1, numel(dims));
    [sub{:}] = ind2sub(dims, j);
    n = sprintf('%s[%s]', name, strjoin(cellfun(@num2str, sub, 'UniformOutput', false), ','));
end
end

function tables = group(leaves, name, tmeta)
% Leaves sampled at the same times (or, without times, of the same length) share a table
tables = {};
keys = {};
for k = 1:numel(leaves)
    leaf = leaves{k};
    found = 0;
    for j = 1:numel(keys)
        if same_base(keys{j}, leaf)
            found = j;
            break
        end
    end
    if found == 0
        t = struct('name', name, 'names', {cell(1, 0)}, 'columns', {cell(1, 0)}, ...
            'vmeta', {cell(1, 0)}, 'tmeta', tmeta);
        if is_timed(leaf)
            t.names{1} = 'time';
            t.columns{1} = leaf.time;
            t.vmeta{1} = map_or_empty(with_entry(empty_meta(), 'units', leaf.timeUnits));
        end
        tables{end + 1} = t; %#ok<AGROW>
        keys{end + 1} = leaf; %#ok<AGROW>
        found = numel(tables);
    end
    t = tables{found};
    t.names = [t.names, leaf.names];
    t.columns = [t.columns, leaf.columns];
    t.vmeta = [t.vmeta, leaf.vmeta];
    tables{found} = t;
end
if numel(tables) > 1
    for j = 1:numel(tables)
        tables{j}.name = sprintf('%s_%d', name, j);
    end
end
for j = 1:numel(tables)
    tables{j}.names = unique_names(tables{j}.names);
end
end

function tf = is_timed(leaf)
tf = isfield(leaf, 'time') && ~isequal(size(leaf.time), [0 0]);
end

function tf = same_base(a, b)
if is_timed(a) ~= is_timed(b)
    tf = false;
elseif is_timed(a)
    tf = numel(a.time) == numel(b.time) && isequal(a.time, b.time);
else
    tf = size(a.columns{1}, 1) == size(b.columns{1}, 1);
end
end

% ---------------------------------------------------------------------------------------------
% helpers

function names = unique_names(names)
for k = 2:numel(names)
    if any(strcmp(names{k}, names(1:k - 1)))
        base = names{k};
        j = 2;
        while any(strcmp(sprintf('%s_%d', base, j), names))
            j = j + 1;
        end
        names{k} = sprintf('%s_%d', base, j);
    end
end
end

function tables = unique_table_names(tables)
names = cellfun(@(t) t.name, tables, 'UniformOutput', false);
names = unique_names(names);
for k = 1:numel(tables)
    tables{k}.name = names{k};
end
end

function m = empty_meta()
m = struct('keys', {cell(1, 0)}, 'values', {cell(1, 0)});
end

function m = with_entry(m, key, value)
if ischar(value) && isempty(value)
    return
end
k = find(strcmp(key, m.keys), 1);
if isempty(k)
    m.keys{end + 1} = key;
    m.values{end + 1} = value;
else
    m.values{k} = value;
end
end

function m = map_or_empty(meta)
if isempty(meta.keys)
    m = [];
else
    m = recon.msgpack.Map(meta.keys, meta.values);
end
end

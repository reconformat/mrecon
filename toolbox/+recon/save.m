function names = save(path, data, varargin)
%SAVE  Writes MATLAB or Octave results to a meld or a wall.
%   recon.save(PATH, DATA) converts DATA to recon tables and writes them to PATH: a wall if
%   PATH ends in .wll, otherwise a meld. DATA is any of:
%     Simulink.SimulationOutput      every logged result (logsout, yout, xout, To Workspace
%                                    variables); tout is the time of array-format outputs.
%                                    The model's name, solver and times go in the file metadata.
%     Simulink.SimulationData.Dataset one table per distinct time base, named after the
%                                    dataset (NAME_1, NAME_2, ... when there are several).
%                                    Signals are named by element name (or block path and port),
%                                    buses NAME.FIELD, samples of more than one element NAME[K]
%                                    (NAME[I,J] for matrices). Units go in the variable's
%                                    metadata as "units", block paths as "block".
%     timeseries (or an array)       as a dataset of them
%     timetable                      one table, its row times in seconds first (a datetime's
%                                    first time in the table metadata as "start");
%                                    VariableUnits and VariableDescriptions as "units" and "desc"
%     table                          one table, no time
%     struct                         a To Workspace "structure with time"; otherwise fields that
%                                    are vectors or matrices (a row per sample; NAME[K] for each
%                                    column) go into tables by length (nested structs as
%                                    NAME.FIELD), a vector field named time, Time or t first,
%                                    and other fields are converted under their own names, so a
%                                    struct from load works
%     matrix                         one table: a column per column (NAME[K], or 'Names'),
%                                    after "time" when 'Time' is given
%     cell                           each element
%     a .mat file name               what load gives for it (in Octave: v4, v6, v7, and v7.3
%                                    when Octave has HDF5; not MATLAB objects such as timeseries)
%   Every table but a table's has a first variable "time" (or the timetable's row-times name).
%   NAMES = recon.save(...) returns the names of the tables written.
%
%   Options:
%     'Format'    'meld' or 'wall' (default: from PATH)
%     'Name'      the name of tables DATA does not name (default 'data', or the .mat file's)
%     'Metadata'  file metadata (a struct or map), added to what DATA gives
%     'Time'      for a matrix DATA: its time vector (a matrix with a column per sample is
%                 transposed)
%     'Names'     for a matrix DATA: the names of its columns
%     'Compress'  for a meld: true (or 'gzip') to store its blocks as gzip members, with the
%                 shuffle filter on float columns (see recon.MeldWriter; default false)
%     'Shuffle'   for a compressed meld: false to leave the shuffle filter out
%
%   See also recon.toStruct, recon.toMatrix, recon.toTimetable, recon.toDataset,
%   recon.MeldWriter, recon.WallWriter.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

opts = recon.internal.writer_options(varargin, {'Format', 'Name', 'Metadata', 'Time', 'Names', ...
    'Compress', 'Shuffle'});
path = char(path);
name = opts.Name;
if (ischar(data) || isa(data, 'string')) && isscalar(cellstr(data))
    file = char(data);
    [~, base, ext] = fileparts(file);
    if ~strcmpi(ext, '.mat')
        error('recon:convert:unsupported', 'Not a .mat file: %s', file);
    end
    data = load(file);
    if isempty(name)
        name = base;
    end
end
if isempty(name)
    name = 'data';
end
format = opts.Format;
if isempty(format)
    [~, ~, ext] = fileparts(path);
    if strcmpi(ext, '.wll')
        format = 'wall';
    else
        format = 'meld';
    end
end
format = lower(char(format));
if ~any(strcmp(format, {'meld', 'wall'}))
    error('recon:arguments', 'Format is ''meld'' or ''wall''');
end
if strcmp(format, 'wall') && ~(isempty(opts.Compress) || isequal(opts.Compress, false))
    error('recon:arguments', 'A wall is never compressed (7.3)');
end
[tables, fmeta] = recon.internal.collect(data, char(name), opts.Time, opts.Names);
fmeta = merged(fmeta, opts.Metadata);
if strcmp(format, 'meld')
    write_meld(path, tables, fmeta, {'Compress', opts.Compress, 'Shuffle', opts.Shuffle});
else
    write_wall(path, tables, fmeta);
end
names = cellfun(@(t) t.name, tables, 'UniformOutput', false);
end

function m = merged(m, extra)
extra = recon.internal.check_metadata(extra, 'the file');
if isempty(extra)
    return
end
if isa(extra, 'containers.Map')
    keys = extra.keys();
    values = extra.values();
elseif isstruct(extra)
    keys = fieldnames(extra)';
    values = struct2cell(extra)';
else
    keys = extra.Keys;
    values = extra.Values;
end
if isempty(m)
    m = recon.msgpack.Map(keys, values);
else
    m = recon.msgpack.Map([m.Keys, keys], [m.Values, values]);   % a repeated key: the last value
end
end

function write_meld(path, tables, fmeta, options)
m = recon.MeldWriter(path, 'Metadata', fmeta, options{:});
writers = declare(m, tables);
m.finalize();
for k = 1:numel(tables)
    t = tables{k};
    for j = 1:numel(t.names)
        writers{k}.write(t.names{j}, t.columns{j});
    end
end
m.close();
end

function write_wall(path, tables, fmeta)
w = recon.WallWriter(path, 'Metadata', fmeta);
writers = declare(w, tables);
w.finalize();
for k = 1:numel(tables)
    t = tables{k};
    if isempty(t.columns)
        continue
    end
    classes = cellfun(@class, t.columns, 'UniformOutput', false);
    if ~any(cellfun(@iscell, t.columns)) && all(strcmp(classes, classes{1}))
        writers{k}.addRows([t.columns{:}]);
    else
        rows = size(t.columns{1}, 1);
        for r = 1:rows
            row = cell(1, numel(t.columns));
            for j = 1:numel(t.columns)
                c = t.columns{j};
                if iscell(c)
                    row{j} = c{r};
                else
                    row{j} = c(r);
                end
            end
            writers{k}.addRow(row);
        end
    end
end
w.close();
end

function writers = declare(file, tables)
writers = cell(1, numel(tables));
for k = 1:numel(tables)
    t = tables{k};
    writers{k} = file.addTable(t.name, 'Metadata', t.tmeta);
    lengths = cellfun(@(c) size(c, 1), t.columns);
    if any(lengths ~= lengths(1))
        error('recon:convert:length', 'The variables of %s have different lengths', t.name);
    end
    for j = 1:numel(t.names)
        writers{k}.addSignal(t.names{j}, 'Metadata', t.vmeta{j}, ...
            'Float32', isa(t.columns{j}, 'single'));
    end
end
end

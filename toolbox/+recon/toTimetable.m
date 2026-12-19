function tt = toTimetable(t, varargin)
%TOTIMETABLE  A recon table as a timetable (MATLAB).
%   TT = recon.toTimetable(T) with T a table of a meld or wall (recon.MeldTable,
%   recon.WallTable). The row times are the variable named "time" (any case) or "t", else the
%   first variable, as durations in seconds; the timetable's row-times name is that variable's
%   name. Every other available variable becomes a timetable variable, with the "units" and
%   "desc" of its metadata as VariableUnits and VariableDescriptions. Names longer than
%   namelengthmax are shortened (and made unique), as are names clashing with the row-times
%   name.
%
%   Options: 'Time' (the row-times variable), 'Variables' (a cell of the variables to include).
%
%   See also recon.toDataset, recon.save.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if recon.internal.is_octave() || exist('timetable', 'file') == 0 && exist('timetable', 'class') == 0
    error('recon:convert:unavailable', 'timetable needs MATLAB R2016b or later');
end
opts = recon.internal.writer_options(varargin, {'Time', 'Variables'});
timeName = recon.internal.time_variable(t, opts.Time);
names = opts.Variables;
if isempty(names)
    names = t.Variables;
end
names = cellstr(names);
names = names(~strcmp(names, timeName));
keep = cellfun(@(n) t.isAvailable(n), names);
names = names(keep);
time = seconds(double(t.data(timeName)));
values = cell(1, numel(names));
units = cell(1, numel(names));
descs = cell(1, numel(names));
for k = 1:numel(names)
    values{k} = t.data(names{k});
    meta = t.variableMetadata(names{k});
    units{k} = text_entry(meta, 'units');
    descs{k} = text_entry(meta, 'desc');
end
tt = timetable(values{:}, 'RowTimes', time);
dimName = shortened({timeName}, {'Variables'});
varNames = shortened(names, [dimName, {'Variables'}]);
tt.Properties.DimensionNames = {dimName{1}, 'Variables'};
if ~isempty(varNames)
    tt.Properties.VariableNames = varNames;
    tt.Properties.VariableUnits = units;
    tt.Properties.VariableDescriptions = descs;
end
end

function s = text_entry(meta, key)
s = '';
if isa(meta, 'recon.msgpack.Map') && meta.isKey(key)
    v = meta.get(key);
    if ischar(v)
        s = v;
    end
end
end

function names = shortened(names, taken)
names = matlab.lang.makeUniqueStrings(names, taken, namelengthmax);
end

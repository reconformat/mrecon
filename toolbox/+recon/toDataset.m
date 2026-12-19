function ds = toDataset(x, varargin)
%TODATASET  A meld or wall, or one of its tables, as a Simulink.SimulationData.Dataset.
%   DS = recon.toDataset(X) with X a reader (recon.MeldReader, recon.Wall) or a table
%   (recon.MeldTable, recon.WallTable). Each numeric or logical variable of a table becomes a
%   timeseries element against the table's time (see recon.toTimetable for how it is chosen),
%   with the "units" of its metadata as DataInfo.Units. Elements are named after their variable,
%   or TABLE.VARIABLE when X has more than one table. Needs Simulink.
%
%   Options: 'Name' (the dataset's name; default the table's, or 'recon').
%
%   See also recon.toTimetable, recon.save.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if recon.internal.is_octave() || exist('Simulink.SimulationData.Dataset', 'class') == 0
    error('recon:convert:unavailable', 'Simulink.SimulationData.Dataset needs Simulink');
end
opts = recon.internal.writer_options(varargin, {'Name'});
if isa(x, 'recon.MeldReader') || isa(x, 'recon.Wall')
    tables = cellfun(@(n) x.table(n), x.TableNames, 'UniformOutput', false);
    name = 'recon';
else
    tables = {x};
    name = x.Name;
end
if ~isempty(opts.Name)
    name = char(opts.Name);
end
ds = Simulink.SimulationData.Dataset();
ds.Name = name;
prefix = numel(tables) > 1;
for k = 1:numel(tables)
    t = tables{k};
    timeName = recon.internal.time_variable(t, []);
    time = double(t.data(timeName));
    for v = t.Variables
        n = v{1};
        if strcmp(n, timeName) || ~t.isAvailable(n)
            continue
        end
        values = t.data(n);
        if ~(isnumeric(values) || islogical(values))
            warning('recon:convert:skipped', 'Left out %s.%s: not numbers', t.Name, n);
            continue
        end
        label = n;
        if prefix
            label = [t.Name '.' n];
        end
        ts = timeseries(values, time, 'Name', label);
        meta = t.variableMetadata(n);
        if meta.isKey('units') && ischar(meta.get('units'))
            ts.DataInfo.Units = meta.get('units');
        end
        ds = ds.addElement(ts, label);
    end
end
end

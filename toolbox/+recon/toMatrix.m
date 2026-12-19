function [values, time, names] = toMatrix(t, varargin)
%TOMATRIX  A recon table as a matrix of its numeric variables and a time vector.
%   [VALUES, TIME, NAMES] = recon.toMatrix(T) with T a table of a meld or wall
%   (recon.MeldTable, recon.WallTable). TIME is the table's time variable ("time" in any case,
%   or "t", else the first variable) as a column of doubles; VALUES has a column of doubles for
%   each other available variable of numbers or booleans, named by NAMES. Variables of text
%   (or other values) are left out with a recon:convert:skipped warning.
%
%   Options: 'Time' (the time variable), 'Variables' (a cell of the variables to include).
%
%   See also recon.toStruct, recon.save.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

opts = recon.internal.writer_options(varargin, {'Time', 'Variables'});
timeName = recon.internal.time_variable(t, opts.Time);
names = opts.Variables;
if isempty(names)
    names = t.Variables;
end
names = reshape(cellstr(names), 1, []);
names = names(~strcmp(names, timeName));
time = double(t.data(timeName));
columns = cell(1, numel(names));
keep = false(1, numel(names));
for k = 1:numel(names)
    if ~t.isAvailable(names{k})
        continue
    end
    c = t.data(names{k});
    if isnumeric(c) || islogical(c)
        columns{k} = double(c);
        keep(k) = true;
    else
        warning('recon:convert:skipped', 'Left out %s.%s: not numbers', t.Name, names{k});
    end
end
names = reshape(names(keep), 1, []);   % (1x0 when empty, in Octave too)
if any(keep)
    values = [columns{keep}];
else
    values = zeros(numel(time), 0);
end
end

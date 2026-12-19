function [s, names] = toStruct(x, varargin)
%TOSTRUCT  A recon table, or every table of a file, as a struct of columns (MATLAB and Octave).
%   [S, NAMES] = recon.toStruct(T) with T a table of a meld or wall (recon.MeldTable,
%   recon.WallTable): a field per available variable holding its column (see the table's data
%   method), the field name made valid and unique from the variable name. NAMES holds the
%   variable names in field order, so S.(F{K}) is variable NAMES{K} with F = fieldnames(S).
%
%   S = recon.toStruct(R) with R a reader (recon.MeldReader, recon.Wall): a field per table,
%   each holding that table's struct. NAMES then holds the table names.
%
%   Options: 'Variables' (a cell of the variables to include, for a table).
%
%   See also recon.toMatrix, recon.save.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

opts = recon.internal.writer_options(varargin, {'Variables'});
s = struct();
if isa(x, 'recon.MeldReader') || isa(x, 'recon.Wall')
    if ~isempty(opts.Variables)
        error('recon:arguments', 'Variables are for a table, not a file');
    end
    names = x.TableNames;
    fields = recon.internal.field_names(names);
    for k = 1:numel(names)
        s.(fields{k}) = recon.toStruct(x.table(names{k}));
    end
    return
end
names = opts.Variables;
if isempty(names)
    names = x.Variables;
end
names = reshape(cellstr(names), 1, []);
keep = false(1, numel(names));
for k = 1:numel(names)
    keep(k) = x.isAvailable(names{k});
end
names = reshape(names(keep), 1, []);
fields = recon.internal.field_names(names);
for k = 1:numel(names)
    s.(fields{k}) = x.data(names{k});
end
end

function out = concat_columns(parts)
%CONCAT_COLUMNS  Joins pieces of one column, decoded separately, into one row.
%   OUT = recon.internal.concat_columns(PARTS) joins the 1xN rows in the cell PARTS. Pieces of
%   one class join as that class; numbers of different classes join as double when one is
%   single or double and as a cell otherwise (int64 and uint64 hold different ranges); anything
%   else, booleans with numbers among it, joins as a cell.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

parts = parts(~cellfun('isempty', parts));
if isempty(parts)
    out = zeros(1, 0);
    return
end
if numel(parts) == 1
    out = parts{1};
    return
end
classes = cellfun(@class, parts, 'UniformOutput', false);
if all(strcmp(classes, classes{1})) && ~strcmp(classes{1}, 'cell')
    out = [parts{:}];
    return
end
numeric = cellfun(@isnumeric, parts);
floats = strcmp(classes, 'double') | strcmp(classes, 'single');
if all(numeric) && any(floats)
    parts = cellfun(@double, parts, 'UniformOutput', false);
    out = [parts{:}];
    return
end
for k = 1:numel(parts)
    if ~iscell(parts{k})
        parts{k} = num2cell(parts{k});
    end
end
out = [parts{:}];
end

function out = to_numbers(values, name)
%TO_NUMBERS  A column as doubles: integers and booleans converted, nil as NaN.
%   OUT = recon.internal.to_numbers(VALUES, NAME) converts a column as the readers' data
%   methods return it. Any other value raises recon:data:notNumeric, naming NAME.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if ~iscell(values)
    out = double(values);
    return
end
out = zeros(size(values));
for k = 1:numel(values)
    v = values{k};
    if isempty(v) && isa(v, 'double')
        out(k) = NaN;
    elseif (isnumeric(v) || islogical(v)) && isscalar(v) && ~isa(v, 'uint8')
        out(k) = double(v);
    else
        error('recon:data:notNumeric', 'Value %d of %s is a %s, not a number', k, name, ...
            class(v));
    end
end
end

function fields = field_names(names)
%FIELD_NAMES  Valid, unique struct field names for NAMES (in order). Not public API.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

fields = cell(size(names));
for k = 1:numel(names)
    f = regexprep(names{k}, '[^A-Za-z0-9_]', '_');
    if isempty(f) || ~isletter(f(1))
        f = ['x' f];
    end
    if numel(f) > namelengthmax
        f = f(1:namelengthmax);
    end
    if iskeyword(f)
        f = ['x' f(1:min(end, namelengthmax - 1))];
    end
    base = f;
    j = 1;
    while any(strcmp(f, fields(1:k - 1)))
        suffix = sprintf('_%d', j);
        f = [base(1:min(end, namelengthmax - numel(suffix))) suffix];
        j = j + 1;
    end
    fields{k} = f;
end
end

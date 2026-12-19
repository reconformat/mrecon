function name = time_variable(t, given)
%TIME_VARIABLE  The time variable of a recon table: GIVEN, else "time" (any case) or "t", else
%   the first variable. Not public API.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

names = t.Variables;
if ~isempty(given)
    name = char(given);
    if ~any(strcmp(name, names))
        error('recon:name:unknown', '%s has no variable "%s"', t.Name, name);
    end
    return
end
if isempty(names)
    error('recon:convert:time', '%s has no variables', t.Name);
end
k = find(strcmpi(names, 'time'), 1);
if isempty(k)
    k = find(strcmp(names, 't'), 1);
end
if isempty(k)
    k = 1;
end
name = names{k};
end

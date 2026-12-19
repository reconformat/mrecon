function name = check_name(name, what)
%CHECK_NAME  A name as a character vector, refusing an empty one or one that is not text.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if isa(name, 'string') && isscalar(name)
    name = char(name);
end
if ~ischar(name) || isempty(name) || size(name, 1) ~= 1
    error('recon:writer:name', 'A %s name must be non-empty text', what);
end
end

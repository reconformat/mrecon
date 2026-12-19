function s = from(x)
%FROM  A byte source for a file name, a URL or bytes in memory.
%   S = recon.source.from(X) returns:
%     recon.source.Url     when X is a character vector or string starting http:// or https://
%     recon.source.File    when X is any other character vector or string (a path)
%     recon.source.Memory  when X is a uint8 vector
%     X itself             when X is already a source (any object with read and readAll)
%
%   See also recon.source.File, recon.source.Memory, recon.source.Url.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if isa(x, 'string') && isscalar(x)
    x = char(x);
end
if ischar(x)
    if ~isempty(regexpi(x, '^https?://', 'once'))
        s = recon.source.Url(x);
    else
        s = recon.source.File(x);
    end
elseif isa(x, 'uint8')
    s = recon.source.Memory(x);
elseif isobject(x) && ismethod(x, 'read') && ismethod(x, 'readAll')
    s = x;
else
    error('recon:source:type', ...
        'Expected a file name, a URL, a uint8 vector of bytes or a source, not %s', class(x));
end
end

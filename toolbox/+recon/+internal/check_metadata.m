function m = check_metadata(m, what)
%CHECK_METADATA  Metadata as given to a writer: [] for none, else a map recon.msgpack.encode
%   can write (a recon.msgpack.Map, a scalar struct or a containers.Map).

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if isempty(m) && ~isa(m, 'recon.msgpack.Map') && ~isstruct(m)
    m = [];
    return
end
if ~(isa(m, 'recon.msgpack.Map') || (isstruct(m) && isscalar(m)) || isa(m, 'containers.Map'))
    error('recon:writer:metadata', 'The metadata of %s must be a map or a struct', what);
end
recon.msgpack.encode(m);   % refuses what cannot be written, now rather than later
end

function b = metadata_bytes(m)
%METADATA_BYTES  Encoded metadata: an empty map for none (older readers need the key).

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if isempty(m) && ~isa(m, 'recon.msgpack.Map') && ~isstruct(m)
    b = uint8(128);
else
    b = recon.msgpack.encode(m);
end
end

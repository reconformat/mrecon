function m = as_map(value)
%AS_MAP  A header value as a map: absent and nil are an empty map (CLARIFICATIONS.md 3.3).
%   M = recon.internal.as_map(VALUE) returns VALUE if it is a recon.msgpack.Map and an empty
%   map otherwise.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if isa(value, 'recon.msgpack.Map')
    m = value;
else
    m = recon.msgpack.Map();
end
end

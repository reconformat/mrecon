function m = metadata_of(value)
%METADATA_OF  Metadata as the canonical form has it: nil and absent are an empty map (3.3).
%   M = recon.internal.metadata_of(VALUE) returns an empty recon.msgpack.Map for [] (nil or
%   absent) and VALUE itself otherwise.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if isempty(value) && isnumeric(value)
    m = recon.msgpack.Map();
else
    m = value;
end
end

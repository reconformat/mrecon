function b = msgpack_header(kind, n)
%MSGPACK_HEADER  The header of a msgpack map or array of N entries (KIND 'map' or 'array').

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if strcmp(kind, 'map')
    small = 128;
    codes = [222 223];
else
    small = 144;
    codes = [220 221];
end
if n < 16
    b = uint8(small + n);
elseif n < 65536
    b = uint8([codes(1), floor(n / 256), mod(n, 256)]);
else
    b = uint8([codes(2), mod(floor(n ./ 2 .^ [24 16 8 0]), 256)]);
end
end

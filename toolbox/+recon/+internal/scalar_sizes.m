function sz = scalar_sizes(b, p)
%SCALAR_SIZES  The size of the msgpack scalar starting at each of the positions P.
%   SZ = recon.internal.scalar_sizes(B, P) returns, for each position in P, the number of
%   bytes of the scalar that starts at B(P): nil, booleans, numbers, str and bin. It returns
%   0 where a container or an ext starts, whose size its first bytes do not give, and where a
%   str or bin length runs past the end of B. P must lie within B.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

persistent fixed
if isempty(fixed)
    fixed = zeros(1, 256);
    fixed(1:128) = 1;            % positive fixint
    fixed(225:256) = 1;          % negative fixint
    fixed(161:192) = 1 + (0:31); % fixstr: the marker and 0-31 bytes
    fixed(193) = 1;              % nil
    fixed(195:196) = 1;          % false, true
    fixed(203) = 5;              % float 32
    fixed(204) = 9;              % float 64
    fixed(205:208) = [2 3 5 9];  % uint 8-64
    fixed(209:212) = [2 3 5 9];  % int 8-64
end
n = numel(b);
c = double(b(p));
sz = reshape(fixed(c + 1), size(p));
% str and bin: the marker, a length of 1, 2 or 4 bytes, and the data
var = (c >= 196 & c <= 198) | (c >= 217 & c <= 219);
if any(var(:))
    q = p(var);
    k = c(var);
    w = 2 .^ mod(k - 196, 3);  % length bytes: c4/d9 1, c5/da 2, c6/db 4
    w(k >= 217) = 2 .^ (k(k >= 217) - 217);
    s = zeros(size(q));
    ok = q + w <= n;
    for j = 1:4
        use = ok & w >= j;
        s(use) = s(use) * 256 + double(b(q(use) + j));
    end
    s = 1 + w + s;
    s(~ok) = 0;
    sz(var) = s;
end
end

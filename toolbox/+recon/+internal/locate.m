function block = locate(entry)
%LOCATE  A data block's offset and length from a meld header entry (CLARIFICATIONS.md 6.4).
%   BLOCK = recon.internal.locate(ENTRY) returns [i; l] as doubles from the map ENTRY, or []
%   when either is not an unsigned integer: a placeholder left by an interrupted writer, or
%   absent. Such data is missing, and its value is never used as an offset.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

i = entry.get('i', []);
l = entry.get('l', []);
if isunsigned(i) && isunsigned(l)
    block = [double(i); double(l)];
else
    block = [];
end
end

function tf = isunsigned(x)
tf = isinteger(x) && isscalar(x) && x >= 0;
end

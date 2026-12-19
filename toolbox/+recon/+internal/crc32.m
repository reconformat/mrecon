function crc = crc32(bytes)
%CRC32  The CRC-32 of gzip (ISO 3309), vectorised.
%   CRC = recon.internal.crc32(BYTES) is the CRC of the uint8 vector BYTES, as a double.
%
%   A CRC is linear: the CRC of A then B (from a zero register) is the CRC of A shifted by
%   |B| zero bytes, XOR the CRC of B. So every byte's CRC is taken from the table at once, and
%   neighbouring pieces are joined pairwise, log2(N) times, each time for all pairs at once.
%   A shift by 2^K bytes is a linear map, applied as four 256-entry tables (one per byte of
%   the register) and squared from one level to the next. Not public API.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

persistent T shifts
if isempty(T)
    T = 0:255;
    for k = 1:8
        odd = mod(T, 2) == 1;
        T = floor(T / 2);
        T(odd) = bitxor(T(odd), 3988292384);   % 0xEDB88320
    end
    b = 0:255;
    shifts = {[T; b; b * 256; b * 65536]};   % the register shifted by one zero byte
end
n = numel(bytes);
if n == 0
    crc = 0;
    return
end
x = T(double(reshape(bytes, 1, [])) + 1);
levels = ceil(log2(n));
% Zero bytes in front leave a CRC from a zero register unchanged
x = [zeros(1, 2 ^ levels - n), x];
% shifts{K}: the register shifted by 2^(K-1) zero bytes, made once and kept
while numel(shifts) < levels + 1
    shift = shifts{end};
    b = 0:255;
    basis = [b; b * 256; b * 65536; b * 16777216];
    shifts{end + 1} = reshape(apply(shift, apply(shift, basis(:).')), 4, 256); %#ok<AGROW>
end
for level = 1:levels
    x = bitxor(apply(shifts{level}, x(1:2:end)), x(2:2:end));
end
% The initial register 0xFFFFFFFF, shifted by N bytes, and the final complement
init = 4294967295;
for level = 1:levels + 1
    if bitand(n, 2 ^ (level - 1))
        init = apply(shifts{level}, init);
    end
end
crc = bitxor(bitxor(x, init), 4294967295);
end

function y = apply(map, x)
y = bitxor(bitxor(map(1, mod(x, 256) + 1), map(2, mod(floor(x / 256), 256) + 1)), ...
    bitxor(map(3, mod(floor(x / 65536), 256) + 1), map(4, floor(x / 16777216) + 1)));
y = reshape(y, size(x));
end

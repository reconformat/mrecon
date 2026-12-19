function out = gunzip_member(bytes)
%GUNZIP_MEMBER  Decompresses one gzip member (RFC 1952) in M-code.
%   OUT = recon.internal.gunzip_member(BYTES) is the uint8 row the member BYTES holds; BYTES
%   must be exactly one member. Checks the header, the CRC-32 and the length; raises
%   recon:data:corrupt otherwise. Not public API (see recon.internal.gunzip_blocks).

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

b = reshape(bytes, 1, []);
n = numel(b);
if n < 18 || b(1) ~= 31 || b(2) ~= 139
    corrupt('it is not a gzip member');
end
if b(3) ~= 8
    corrupt('its compression method is not deflate');
end
flags = double(b(4));
if flags >= 32
    corrupt('reserved flags are set');
end
p = 11;
if bitand(flags, 4)                                   % FEXTRA
    p = p + 2 + double(b(p)) + 256 * double(b(min(p + 1, n)));
end
for flag = [8 16]                                     % FNAME, FCOMMENT: zero-terminated
    if bitand(flags, flag)
        z = find(b(min(p, n + 1):end) == 0, 1);
        if isempty(z)
            corrupt('its header is incomplete');
        end
        p = p + z;
    end
end
if bitand(flags, 2)                                   % FHCRC
    p = p + 2;
end
if p > n - 8
    corrupt('its header is incomplete');
end
[out, next] = recon.internal.inflate(b(1:n - 8), p);
if next ~= n - 7
    corrupt('its size does not match its data');
end
trailer = double(b(n - 7:n));
crc = trailer(1:4) * [1; 256; 65536; 16777216];
isize = trailer(5:8) * [1; 256; 65536; 16777216];
if mod(numel(out), 4294967296) ~= isize
    corrupt('its length check fails');
end
if recon.internal.crc32(out) ~= crc
    corrupt('its CRC check fails');
end
end

function corrupt(what)
error('recon:data:corrupt', 'A gzip block is corrupt: %s', what);
end

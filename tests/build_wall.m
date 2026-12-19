% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function bytes = build_wall(header, entries)
%BUILD_WALL  The bytes of a wall file, for tests: it can write what writers refuse.
%   BYTES = build_wall(HEADER, ENTRIES) encodes HEADER (a value recon.msgpack.encode takes)
%   and each of ENTRIES: a value to encode, or uint8 bytes to use as the entry's msgpack.
bytes = [uint8('recon:wall:v01'), frame(recon.msgpack.encode(header))];
for k = 1:numel(entries)
    e = entries{k};
    if ~isa(e, 'uint8')
        e = recon.msgpack.encode(e);
    end
    bytes = [bytes, frame(e)]; %#ok<AGROW>
end
end

function out = frame(b)
b = reshape(b, 1, []);
out = [be32(numel(b)), b];
end

function b = be32(n)
b = uint8(mod(floor(n ./ 2 .^ [24 16 8 0]), 256));
end

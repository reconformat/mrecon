% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function bytes = build_meld(header, blocks)
%BUILD_MELD  The bytes of a meld file, for tests: it can write what writers refuse.
%   BYTES = build_meld(HEADER, BLOCKS) encodes each of the cell BLOCKS (values, or uint8 bytes
%   used as they are) after the header. In HEADER, a string 'i:K' or 'l:K' stands for block K's
%   offset or length; every other value is written as it is.
encoded = cell(1, numel(blocks));
for k = 1:numel(blocks)
    if isa(blocks{k}, 'uint8')
        encoded{k} = reshape(blocks{k}, 1, []);
    else
        encoded{k} = recon.msgpack.encode(blocks{k});
    end
end
lengths = cellfun(@numel, encoded);
% Reserve generously, then place the blocks after the header and its padding
first = recon.msgpack.encode(fill(header, zeros(1, numel(blocks)) + 2 ^ 40, lengths));
start = 18 + numel(first) + 16;
offsets = start + [0, cumsum(lengths(1:end - 1))];
h = recon.msgpack.encode(fill(header, offsets, lengths));
pad = zeros(1, start - 18 - numel(h), 'uint8');
bytes = [uint8('recon:meld:v01'), be32(numel(h)), h, pad, encoded{:}];
end

function v = fill(v, offsets, lengths)
if ischar(v)
    t = regexp(v, '^([il]):(\d+)$', 'tokens', 'once');
    if ~isempty(t)
        k = str2double(t{2});
        if t{1} == 'i'
            v = uint64(offsets(k));
        else
            v = uint64(lengths(k));
        end
    end
elseif isa(v, 'recon.msgpack.Map')
    values = v.Values;
    for k = 1:numel(values)
        values{k} = fill(values{k}, offsets, lengths);
    end
    v = recon.msgpack.Map(v.Keys, values);
elseif iscell(v)
    for k = 1:numel(v)
        v{k} = fill(v{k}, offsets, lengths);
    end
end
end

function b = be32(n)
b = uint8(mod(floor(n ./ 2 .^ [24 16 8 0]), 256));
end

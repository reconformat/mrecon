function out = gzip_blocks(blocks)
%GZIP_BLOCKS  Compresses byte vectors as gzip members, all in one temporary-folder round trip.
%   OUT = recon.internal.gzip_blocks(BLOCKS) compresses each uint8 vector of the cell BLOCKS
%   into one gzip member (RFC 1952), the uint8 rows of the cell OUT. The blocks are written
%   as files to a new temporary folder, compressed by the platform's gzip in one call (Octave's
%   is built in, on zlib; MATLAB's takes the list of files) and read back. Blocks of fewer
%   than 256 bytes, which gzip hardly shrinks (its member alone takes 18 bytes), are stored
%   in M-code instead, as a member of one stored deflate block: a file costs milliseconds
%   (3 file operations each, about 25 ms on Windows) and melds often have thousands of short
%   columns. Not public API.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

out = cell(size(blocks));
small = cellfun(@numel, blocks) < 256;
for k = reshape(find(small), 1, [])
    out{k} = stored(reshape(blocks{k}, 1, []));
end
blocks = blocks(~small);
if isempty(blocks)
    return
end
big = find(~small);
folder = tempname();
if ~mkdir(folder)
    error('recon:writer:temporary', 'Cannot make a temporary folder %s', folder);
end
cleanup = onCleanup(@() remove(folder)); %#ok<NASGU>
n = numel(blocks);
names = cell(1, n);
for k = 1:n
    names{k} = fullfile(folder, sprintf('b%d', k));
    fid = fopen(names{k}, 'w');
    if fid < 0
        error('recon:writer:temporary', 'Cannot write %s', names{k});
    end
    fwrite(fid, blocks{k}, 'uint8');
    fclose(fid);
end
gzip(names, folder);
for k = 1:n
    fid = fopen([names{k} '.gz'], 'r');
    if fid < 0
        error('recon:writer:gzip', 'gzip did not write %s.gz', names{k});
    end
    out{big(k)} = reshape(fread(fid, Inf, '*uint8'), 1, []);
    fclose(fid);
end
end

function member = stored(bytes)
% A gzip member holding BYTES (fewer than 65536) in one stored deflate block (RFC 1951 3.2.4)
n = numel(bytes);
crc = recon.internal.crc32(bytes);
member = [uint8([31 139 8 0 0 0 0 0 0 255]), uint8([1, mod(n, 256), floor(n / 256), ...
    255 - mod(n, 256), 255 - floor(n / 256)]), bytes, le32(crc), le32(n)];
end

function b = le32(n)
b = uint8(mod(floor(n ./ 2 .^ [0 8 16 24]), 256));
end

function remove(folder)
files = dir(folder);
for k = 1:numel(files)
    if ~files(k).isdir
        delete(fullfile(folder, files(k).name));
    end
end
rmdir(folder);
end

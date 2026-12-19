function out = gunzip_blocks(blocks, method)
%GUNZIP_BLOCKS  Decompresses gzip members, all in one temporary-folder round trip.
%   OUT = recon.internal.gunzip_blocks(BLOCKS) decompresses each uint8 vector of the cell BLOCKS
%   (each one gzip member, CLARIFICATIONS.md 7.1) into the uint8 rows of the cell OUT.
%
%   The members are written one after another to one file in a new temporary folder and
%   decompressed by the platform's gunzip in one call (Octave's runs the gzip program, MATLAB's
%   is built in), then the output is split by each member's length field. If that fails for
%   any reason (no gzip program, or a corrupt block) each block is decompressed by
%   recon.internal.gunzip_member, in M-code, which names a corrupt block with
%   recon:data:corrupt. Batches of less than 4 KiB of compressed bytes skip the round trip and
%   go to M-code directly, which is faster for them. METHOD 'platform' or 'm' uses only one of
%   the two (for tests and benchmarks). Not public API.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if nargin < 2
    method = 'auto';
end
out = cell(size(blocks));
if isempty(blocks)
    return
end
for k = 1:numel(blocks)
    b = blocks{k};
    if numel(b) < 18 || b(1) ~= 31 || b(2) ~= 139
        error('recon:data:corrupt', 'A gzip block is corrupt: it is not a gzip member');
    end
end
SMALL = 4096;   % below this many compressed bytes M-code beats the round trip (CLAUDE.md)
small = sum(cellfun(@numel, blocks)) < SMALL;
if strcmp(method, 'platform') || (strcmp(method, 'auto') && ~small)
    try
        out = platform(blocks);
        return
    catch e
        if strcmp(method, 'platform')
            rethrow(e);
        end
    end
end
for k = 1:numel(blocks)
    out{k} = recon.internal.gunzip_member(blocks{k});
end
end

function out = platform(blocks)
% The members one after another in one file: gunzip gives their outputs one after another
% (RFC 1952 2.2), split by each member's length field, ISIZE
folder = tempname();
if ~mkdir(folder)
    error('recon:data:temporary', 'Cannot make a temporary folder %s', folder);
end
cleanup = onCleanup(@() remove(folder)); %#ok<NASGU>
name = fullfile(folder, 'blocks');
n = numel(blocks);
for k = 1:n
    blocks{k} = reshape(blocks{k}, 1, []);
end
put([name '.gz'], [blocks{:}]);
if recon.internal.is_octave()
    % unpack runs "gzip -d -k -f -r" over the folder, from its parent: one process
    gunzip(folder, fileparts(folder));
else
    gunzip([name '.gz'], folder);
end
joined = take(name);
sizes = zeros(1, n);
for k = 1:n
    sizes(k) = double(blocks{k}(end - 3:end)) * [1; 256; 65536; 16777216];
end
% A member whose length does not match (or anything after a member, which some gunzips
% ignore) leaves the sizes not adding up: recon.internal.gunzip_member then finds which
if sum(sizes) ~= numel(joined)
    error('recon:data:corrupt', 'A gzip block is corrupt: its length check fails');
end
ends = cumsum(sizes);
out = cell(size(blocks));
for k = 1:n
    out{k} = joined(ends(k) - sizes(k) + 1:ends(k));
end
end

function put(path, bytes)
fid = fopen(path, 'w');
if fid < 0
    error('recon:data:temporary', 'Cannot write %s', path);
end
fwrite(fid, bytes, 'uint8');
fclose(fid);
end

function bytes = take(path)
fid = fopen(path, 'r');
if fid < 0
    error('recon:data:temporary', 'Cannot read %s', path);
end
bytes = reshape(fread(fid, Inf, '*uint8'), 1, []);
fclose(fid);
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

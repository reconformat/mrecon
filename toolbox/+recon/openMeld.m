function m = openMeld(x, varargin)
%OPENMELD  Opens a meld file for reading, from a file, a URL or bytes.
%   M = recon.openMeld(X) reads the header of the meld file X: a file name, an http(s) URL, a
%   uint8 vector or a byte source (recon.source.from). It reads the header only, in one read
%   when it is under 64 KiB; each variable's data is read when asked for, one read per block,
%   so a remote file is read with HTTP Range requests and never downloaded whole unless the
%   server ignores Range.
%
%   M = recon.openMeld(X, 'CacheBytes', N) keeps up to N bytes of decoded columns (default
%   64 MiB), so aliases, which share their signal's block, decode it once.
%
%   Example:
%     m = recon.openMeld('results.mld');
%     t = m.table(m.TableNames{1});
%     time = t.data('time');
%
%   See also recon.MeldReader, recon.openWall, recon.open.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

m = recon.MeldReader(recon.source.from(x), varargin{:});
end

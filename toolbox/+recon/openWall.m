function w = openWall(x)
%OPENWALL  Reads a wall file, from a file, a URL or bytes.
%   W = recon.openWall(X) reads the wall file X (a file name, an http(s) URL, a uint8 vector
%   or a byte source, see recon.source.from) in one pass and returns a recon.Wall.
%
%   A wall that ends in an incomplete entry, as one being written does, is not an error: W
%   holds the complete rows, W.Truncated is true and a recon:wall:truncated warning is given
%   (CLARIFICATIONS.md 9). W.refresh() reads entries written since.
%
%   Example:
%     w = recon.openWall('results.wll');
%     t = w.table(w.TableNames{1});
%     plot(t.data('time'), t.data('x'));
%
%   See also recon.Wall, recon.openMeld, recon.open.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

w = recon.Wall(recon.source.from(x));
end

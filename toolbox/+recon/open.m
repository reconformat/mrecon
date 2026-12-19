function r = open(x, varargin)
%OPEN  Opens a wall or meld file, whichever it is.
%   R = recon.open(X) returns a recon.Wall or a recon.MeldReader, from the file's first 14
%   bytes. X is a file name, an http(s) URL, a uint8 vector or a byte source. Options are
%   passed to recon.openMeld.
%
%   See also recon.openWall, recon.openMeld.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

source = recon.source.from(x);
ident = char(reshape(source.read(0, 14), 1, []));
switch ident
    case 'recon:wall:v01'
        r = recon.Wall(source);
    case 'recon:meld:v01'
        r = recon.MeldReader(source, varargin{:});
    otherwise
        ident(ident < 32 | ident > 126) = '?';
        error('recon:format:identifier', 'Not a recon v01 file: it starts "%s"', ident);
end
end

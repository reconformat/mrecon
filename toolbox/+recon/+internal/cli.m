function status = cli(command, varargin)
%CLI  The tools/recon-dump and tools/recon-write commands. Returns the exit status: 0, or 1
%   with the error on standard error. Not public API.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

status = 0;
try
    switch command
        case 'dump'
            recon.dump(varargin{1});
        case 'write'
            recon.internal.write_scenario(varargin{1}, varargin{2});
        otherwise
            error('recon:arguments', 'Unknown command %s', command);
    end
catch e
    fprintf(2, 'recon-%s: %s\n', command, e.message);
    status = 1;
end
end

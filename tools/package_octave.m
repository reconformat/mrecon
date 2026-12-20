% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function file = package_octave(outdir)
%PACKAGE_OCTAVE  Builds the Octave package recon-<version>.tar.gz from toolbox/.
%   FILE = package_octave(OUTDIR) writes it to OUTDIR (default build/) and returns its path.
%   Install it with pkg install FILE, then pkg load recon. Runs in Octave or MATLAB.
root = fileparts(fileparts(mfilename('fullpath')));
if nargin < 1
    outdir = fullfile(root, 'build');
end
addpath(fullfile(root, 'toolbox'));
v = recon.version();
stage = fullfile(outdir, 'octave');
if exist(stage, 'dir')
    rmdir(stage, 's');
end
pkgdir = fullfile(stage, 'recon');
mkdir(fullfile(pkgdir, 'inst'));
copyfile(fullfile(root, 'toolbox', '+recon'), fullfile(pkgdir, 'inst', '+recon'));
copyfile(fullfile(root, 'LICENSE'), fullfile(pkgdir, 'COPYING'));
fid = fopen(fullfile(pkgdir, 'DESCRIPTION'), 'w');
fprintf(fid, 'Name: recon\n');
fprintf(fid, 'Version: %s\n', v);
fprintf(fid, 'Date: %s\n', datestr(now, 'yyyy-mm-dd'));
fprintf(fid, 'Author: CAE Tech Limited\n');
fprintf(fid, 'Maintainer: CAE Tech Limited\n');
fprintf(fid, 'Title: recon simulation results\n');
fprintf(fid, 'Description: Read and write recon simulation result files (wall and meld),\n');
fprintf(fid, ' from local files or over HTTP, gzip-compressed melds included, and convert\n');
fprintf(fid, ' structs, matrices and .mat files to and from them. Functions are in the\n');
fprintf(fid, ' recon namespace: recon.open, recon.WallWriter, recon.MeldWriter, recon.save.\n');
fprintf(fid, 'Categories: File I/O\n');
fprintf(fid, 'Depends: octave (>= 8.0.0)\n');
fprintf(fid, 'License: MIT\n');
fprintf(fid, 'Url: https://github.com/reconformat/mrecon\n');
fclose(fid);
tarfile = fullfile(outdir, sprintf('recon-%s.tar', v));
tar(tarfile, 'recon', stage);
gzip(tarfile, outdir);
delete(tarfile);
file = [tarfile '.gz'];
fprintf('%s\n', file);
end

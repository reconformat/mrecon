% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function file = package_toolbox(outdir)
%PACKAGE_TOOLBOX  Builds the MATLAB toolbox recon-<version>.mltbx from toolbox/.
%   FILE = package_toolbox(OUTDIR) writes it to OUTDIR (default build/) and returns its path.
%   Needs MATLAB R2023a or later to build (matlab.addons.toolbox.ToolboxOptions); the toolbox
%   itself runs on R2022b and later.
root = fileparts(fileparts(mfilename('fullpath')));
if nargin < 1
    outdir = fullfile(root, 'build');
end
addpath(fullfile(root, 'toolbox'));
v = recon.version();
% Stage a copy, so the licence travels with the code
stage = fullfile(outdir, 'matlab', 'recon');
if exist(stage, 'dir')
    rmdir(stage, 's');
end
mkdir(stage);
copyfile(fullfile(root, 'toolbox', '+recon'), fullfile(stage, '+recon'));
copyfile(fullfile(root, 'LICENSE'), fullfile(stage, 'LICENSE'));
copyfile(fullfile(root, 'README.md'), fullfile(stage, 'README.md'));
opts = matlab.addons.toolbox.ToolboxOptions(stage, '7341bfae-9fe7-43d1-bfff-040d8fef3553');
opts.ToolboxName = 'recon';
opts.ToolboxVersion = v;
opts.Summary = 'Read and write recon simulation result files (wall and meld), local or by URL.';
opts.Description = ['recon is a compact format for simulation results. This toolbox reads ' ...
    'and writes its wall (streamed) and meld (columnar) files, gzip-compressed melds ' ...
    'included, from local files or over HTTP, and converts Simulink and MATLAB results ' ...
    '(SimulationOutput, Datasets, timeseries, timetables, structs, matrices, .mat files) to ' ...
    'and from them. Functions are in the recon namespace. Plain M-code: the same code runs ' ...
    'in GNU Octave. MIT licence, Copyright (c) 2026 CAE Tech Limited.'];
opts.AuthorName = 'CAE Tech Limited';
opts.AuthorCompany = 'CAE Tech Limited';
opts.MinimumMatlabRelease = 'R2022b';
opts.ToolboxMatlabPath = {stage};
opts.OutputFile = fullfile(outdir, sprintf('recon-%s.mltbx', v));
matlab.addons.toolbox.packageToolbox(opts);
file = opts.OutputFile;
fprintf('%s\n', file);
end

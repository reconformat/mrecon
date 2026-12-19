% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function failed = run_tests(varargin)
%RUN_TESTS  Runs mrecon's tests in MATLAB or Octave and returns how many failed.
%   FAILED = run_tests() puts ../toolbox on the path and runs every case in tests/test_*.m.
%   run_tests('installed') uses the recon package already on the path (an installed toolbox or
%   Octave package). run_tests(..., 'filter', TEXT) runs only cases whose names contain TEXT.
%
%   URL tests need RECON_TEST_HTTP set to the base URL of tests/http_server.py serving
%   tests/fixtures; they are skipped otherwise.
here = fileparts(mfilename('fullpath'));
addpath(here);
installed = any(strcmp(varargin, 'installed'));
if ~installed
    addpath(fullfile(fileparts(here), 'toolbox'));
end
filter = '';
k = find(strcmp(varargin, 'filter'), 1);
if ~isempty(k)
    filter = varargin{k + 1};
end
tests = list_tests();
failed = 0;
skipped = 0;
ran = 0;
started = tic;
for k = 1:numel(tests)
    if ~isempty(filter) && isempty(strfind(tests(k).name, filter))
        continue
    end
    ran = ran + 1;
    one = tic;
    try
        tests(k).fn();
        fprintf('  ok    %s (%.2f s)\n', tests(k).name, toc(one));
    catch err
        if strcmp(err.identifier, 'mrecon:skip')
            skipped = skipped + 1;
            fprintf('  skip  %s: %s\n', tests(k).name, err.message);
        else
            failed = failed + 1;
            fprintf('  FAIL  %s\n        %s\n', tests(k).name, strrep(err.message, sprintf('\n'), sprintf('\n        ')));
            for s = 1:min(numel(err.stack), 3)
                fprintf('        at %s line %d\n', err.stack(s).name, err.stack(s).line);
            end
        end
    end
end
fprintf('%d tests, %d failed, %d skipped, in %.1f s (recon %s, %s)\n', ran, failed, skipped, ...
    toc(started), recon.version(), runtime());
end

function s = runtime()
if exist('OCTAVE_VERSION', 'builtin')
    s = ['Octave ' OCTAVE_VERSION];
else
    s = ['MATLAB ' version('-release')];
end
end

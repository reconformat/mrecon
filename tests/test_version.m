% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_version()
tests = {@is_semver, @in_namespace};
end

function is_semver()
v = recon.version();
expect_true(ischar(v) && ~isempty(regexp(v, '^\d+\.\d+\.\d+$', 'once')), 'version %s', v);
end

function in_namespace()
% Everything is in the recon namespace: nothing at the top level of toolbox/
root = fileparts(fileparts(mfilename('fullpath')));
top = dir(fullfile(root, 'toolbox'));
names = setdiff({top.name}, {'.', '..', '+recon'});
expect_true(isempty(names), 'unexpected files in toolbox/: %s', strjoin(names, ', '));
end

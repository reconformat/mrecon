% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function skip_test(reason)
%SKIP_TEST  Ends the current test as skipped (run_tests and MreconTests count it as such).
error('mrecon:skip', '%s', reason);
end

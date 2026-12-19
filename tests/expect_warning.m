% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function varargout = expect_warning(fn, id)
%EXPECT_WARNING  Calls FN and fails unless it gives the warning ID; returns FN's outputs.
%   The warning is turned on while FN runs (a warning that is off does not set lastwarn in
%   MATLAB or Octave 8) and what it prints is captured with evalc.
state = warning('query', id);
restore = onCleanup(@() warning(state)); %#ok<NASGU>
warning('on', id);
lastwarn('');
results = cell(1, nargout);
if nargout == 0
    evalc('fn();');
else
    evalc('[results{:}] = fn();');
end
[~, got] = lastwarn();
if ~strcmp(got, id)
    error('tests:warning', 'Expected the warning %s, got "%s"', id, got);
end
varargout = results;
end

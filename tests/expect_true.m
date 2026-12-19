% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function expect_true(condition, varargin)
%EXPECT_TRUE  Fails with the message (sprintf arguments) unless CONDITION is true.
if ~(islogical(condition) || isnumeric(condition)) || ~all(condition(:)) || isempty(condition)
    if isempty(varargin)
        varargin = {'condition is false'};
    end
    error('mrecon:expect', varargin{:});
end
end

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function err = expect_error(fn, id)
%EXPECT_ERROR  Fails unless calling FN raises an error with identifier ID.
try
    fn();
catch err
    if ~strcmp(err.identifier, id)
        error('mrecon:expect', 'Expected error %s, got %s: %s', id, err.identifier, err.message);
    end
    return
end
error('mrecon:expect', 'Expected error %s, but there was none', id);
end

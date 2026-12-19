function check_range(offset, n)
%CHECK_RANGE  Refuses an offset or length that is not a non-negative whole number.
%   recon.source.check_range(OFFSET, N) raises recon:source:range otherwise. N may be Inf.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if ~isnumeric(offset) || ~isscalar(offset) || ~isreal(offset) || offset < 0 ...
        || offset ~= floor(offset) || ~isfinite(offset)
    error('recon:source:range', 'An offset must be a non-negative whole number');
end
if ~isnumeric(n) || ~isscalar(n) || ~isreal(n) || n < 0 || (isfinite(n) && n ~= floor(n))
    error('recon:source:range', 'A length must be a non-negative whole number');
end
end

function out = present_column(values, t)
%PRESENT_COLUMN  A decoded column as readers return it: transformed, as a column.
%   OUT = recon.internal.present_column(VALUES, T) applies the parsed transform T (8.2) to the
%   untransformed row VALUES and returns an N-by-1 column:
%     double     numbers that a double holds exactly (float 32 widened, integers up to 2^53)
%     int64 or uint64   integers beyond 2^53, kept exact
%     logical    booleans
%     cell       anything else
%   An empty column is zeros(0, 1).
%
%   See also recon.transform.apply.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

out = recon.transform.apply(t, values);
out = reshape(out, [], 1);
if isempty(out) && iscell(out)
    out = zeros(0, 1);   % an empty column is the same whatever it was decoded as
end
if isa(out, 'single')
    out = double(out);
elseif isinteger(out)
    limit = 2 ^ 53;
    if isa(out, 'uint64')
        exact = all(out <= uint64(limit));
    else
        exact = all(out <= int64(limit) & out >= -int64(limit));
    end
    if exact
        out = double(out);
    end
end
end

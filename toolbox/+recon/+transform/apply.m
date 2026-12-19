function out = apply(t, values)
%APPLY  Applies a parsed transform to each value (CLARIFICATIONS.md 8.2).
%   OUT = recon.transform.apply(T, VALUES), where T comes from recon.transform.parse and VALUES
%   is a column of values: a numeric or logical vector, or a cell of values of any type.
%
%     T       logical        integer                  single/double    anything else
%     inv     ~x             -x                       -x               unchanged
%     aff     unchanged      double(x)*s + o          double(x)*s + o  unchanged
%
%   aff always multiplies then adds, in double precision, and gives doubles (8.2.1, 8.2.2).
%   inv gives int64 for integers, exactly; int64's minimum, and uint64 values above 2^63,
%   whose negations int64 cannot hold, give doubles. In a cell, only scalar numbers and
%   booleans are changed; strings, nil, bin, arrays and maps are values of "any other type". T = [] returns VALUES unchanged.
%
%   See also recon.transform.parse.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if isempty(t)
    out = values;
elseif iscell(values)
    out = values;
    for k = 1:numel(values)
        v = values{k};
        if (isnumeric(v) || islogical(v)) && isscalar(v) && ~isa(v, 'uint8')
            out{k} = one(t, v);
        end
    end
elseif isnumeric(values) || islogical(values)
    out = one(t, values);
else
    out = values;
end
end

function x = one(t, x)
if islogical(x)
    if strcmp(t.kind, 'inv')
        x = ~x;
    end
elseif strcmp(t.kind, 'aff')
    x = double(x) * t.scale + t.offset;
elseif isfloat(x)
    x = -x;
else
    x = negate(x);
end
end

function r = negate(x)
% Exact integer negation where the result fits int64, else doubles
if isa(x, 'uint64')
    if all(bitshift(x, -63) == 0 | x == bitshift(uint64(1), 63))
        r = zeros(size(x), 'int64');
        small = bitshift(x, -63) == 0;
        r(small) = -int64(x(small));
        r(~small) = intmin('int64');
    else
        r = -double(x);
    end
    return
end
if isa(x, 'int64') && any(x(:) == intmin('int64'))
    r = -double(x);
    return
end
if isa(x, 'int64')
    r = -x;
else
    r = -int64(x);
end
end

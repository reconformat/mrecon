% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function expect_same(actual, expected, what)
%EXPECT_SAME  Fails unless two values have the same class, size and contents.
%   Unlike isequal, int64(1) and 1 differ. Cells and recon.msgpack.Map are compared element by
%   element; NaNs are equal.
if nargin < 3
    what = 'value';
end
problem = differ(actual, expected, what);
if ~isempty(problem)
    error('mrecon:expect', '%s', problem);
end
end

function p = differ(a, b, what)
p = '';
if ~strcmp(class(a), class(b))
    p = sprintf('%s: class %s, expected %s', what, class(a), class(b));
elseif isa(a, 'recon.msgpack.Map')
    p = differ(a.Keys, b.Keys, [what ' keys']);
    if isempty(p)
        p = differ(a.Values, b.Values, [what ' values']);
    end
elseif ~isequal(size(a), size(b))
    p = sprintf('%s: size %s, expected %s', what, mat2str(size(a)), mat2str(size(b)));
elseif iscell(a)
    for k = 1:numel(a)
        p = differ(a{k}, b{k}, sprintf('%s{%d}', what, k));
        if ~isempty(p)
            return
        end
    end
elseif isstruct(a)
    if ~isequal(fieldnames(a), fieldnames(b))
        p = sprintf('%s: fields differ', what);
        return
    end
    names = fieldnames(a);
    for k = 1:numel(names)
        p = differ(a.(names{k}), b.(names{k}), [what '.' names{k}]);
        if ~isempty(p)
            return
        end
    end
elseif ~isequaln(a, b)
    if (isnumeric(a) || islogical(a) || ischar(a)) && numel(a) <= 20
        p = sprintf('%s: %s, expected %s', what, mat2str(a), mat2str(b));
    else
        p = sprintf('%s: contents differ', what);
    end
end
end

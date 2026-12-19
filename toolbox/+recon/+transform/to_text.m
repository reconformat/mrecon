function text = to_text(t)
%TO_TEXT  Writes a transform as a string, for writers (CLARIFICATIONS.md 8.1).
%   TEXT = recon.transform.to_text(T) returns 'inv', or 'aff(S,O)' with each number in the
%   shortest form that reads back as the same double, with '.' whatever the locale. T is a
%   struct as recon.transform.parse returns. Non-finite numbers raise recon:transform:invalid
%   (8.1.3). T = [] (no transform) raises it too: a writer omits the key instead (8.1.4).
%
%   See also recon.transform.parse.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if ~isstruct(t) || ~isscalar(t) || ~isfield(t, 'kind')
    error('recon:transform:invalid', 'Expected a transform struct from recon.transform.parse');
end
switch t.kind
    case 'inv'
        text = 'inv';
    case 'aff'
        if ~isfinite(t.scale) || ~isfinite(t.offset)
            error('recon:transform:invalid', ...
                'A transform''s scale and offset must be finite, not %g and %g', t.scale, t.offset);
        end
        text = ['aff(' shortest(double(t.scale)) ',' shortest(double(t.offset)) ')'];
    otherwise
        error('recon:transform:invalid', 'Unknown transform kind %s', t.kind);
end
end

function s = shortest(x)
for digits = 15:17
    s = sprintf(['%.' num2str(digits) 'g'], x);
    if str2double(s) == x
        return
    end
end
end

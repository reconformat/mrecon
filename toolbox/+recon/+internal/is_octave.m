function tf = is_octave()
%IS_OCTAVE  Whether the code is running in GNU Octave rather than MATLAB.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

persistent octave
if isempty(octave)
    octave = exist('OCTAVE_VERSION', 'builtin') ~= 0;
end
tf = octave;
end

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = list_tests(as_struct)
%LIST_TESTS  Every test case in tests/test_*.m.
%   TESTS = list_tests() returns a struct array with fields name and fn (a function handle).
%   Each test file is a function returning a cell of handles to its local test functions, a
%   form MATLAB and Octave both run. list_tests(true) returns one struct whose fields are the
%   cases, as matlab.unittest's TestParameter wants.
here = fileparts(mfilename('fullpath'));
files = dir(fullfile(here, 'test_*.m'));
tests = struct('name', {}, 'fn', {});
for f = 1:numel(files)
    file = files(f).name(1:end - 2);
    handles = feval(file);
    for k = 1:numel(handles)
        name = regexprep(func2str(handles{k}), '^@', '');
        tests(end + 1) = struct('name', [file(6:end) '__' name], 'fn', handles{k}); %#ok<AGROW>
    end
end
if nargin > 0 && as_struct
    s = struct();
    for k = 1:numel(tests)
        s.(tests(k).name(1:min(end, namelengthmax))) = tests(k).fn;
    end
    tests = s;
end
end

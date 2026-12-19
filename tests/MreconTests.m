% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

classdef MreconTests < matlab.unittest.TestCase
    %MRECONTESTS  mrecon's tests (tests/test_*.m) under matlab.unittest, one test per case.
    %   With tests/ and toolbox/ on the path: results = runtests('MreconTests').
    %   Octave runs the same cases with run_tests.

    properties (TestParameter)
        scenario = list_tests(true)
    end

    methods (Test)
        function runs(tc, scenario)
            try
                scenario();
            catch err
                if strcmp(err.identifier, 'mrecon:skip')
                    tc.assumeFail(err.message);
                else
                    rethrow(err);
                end
            end
        end
    end
end

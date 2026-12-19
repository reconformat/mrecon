% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

classdef CountingSource < handle
    %COUNTINGSOURCE  A byte source in memory that counts its reads, for tests.
    properties
        Bytes
        Reads = 0
        Ranges = zeros(0, 2)
    end

    methods
        function s = CountingSource(bytes)
            s.Bytes = reshape(uint8(bytes), 1, []);
        end

        function b = read(s, offset, n)
            s.Reads = s.Reads + 1;
            s.Ranges(end + 1, :) = [offset, n];
            last = min(numel(s.Bytes), offset + n);
            b = s.Bytes(offset + 1:last);
        end

        function b = readAll(s)
            b = s.Bytes;
        end

        function n = byteCount(s)
            n = numel(s.Bytes);
        end
    end
end

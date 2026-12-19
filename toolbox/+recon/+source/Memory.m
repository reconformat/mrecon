classdef Memory < handle
    %MEMORY  Bytes already in memory, read like a file.
    %   S = recon.source.Memory(BYTES) makes a source over the uint8 vector BYTES.
    %
    %   Memory methods:
    %     read      - BYTES = read(S, OFFSET, N): up to N bytes from the 0-based OFFSET
    %     readAll   - every byte
    %     byteCount - the number of bytes
    %
    %   See also recon.source.from, recon.source.File, recon.source.Url.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Bytes = zeros(1, 0, 'uint8')
    end

    methods
        function s = Memory(bytes)
            if ~isa(bytes, 'uint8') || (~isempty(bytes) && ~isvector(bytes))
                error('recon:source:type', 'A memory source needs a uint8 vector of bytes');
            end
            s.Bytes = reshape(bytes, 1, []);
        end

        function bytes = read(s, offset, n)
            %READ  Up to N bytes from the 0-based OFFSET: fewer only where the bytes end.
            recon.source.check_range(offset, n);
            last = min(offset + n, numel(s.Bytes));
            bytes = s.Bytes(offset + 1:last);
            if isempty(bytes)
                bytes = zeros(1, 0, 'uint8');
            end
        end

        function bytes = readAll(s)
            %READALL  Every byte.
            bytes = s.Bytes;
        end

        function n = byteCount(s)
            %BYTECOUNT  The number of bytes.
            n = numel(s.Bytes);
        end
    end
end

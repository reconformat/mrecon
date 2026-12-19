classdef File < handle
    %FILE  The bytes of a local file, read on demand.
    %   S = recon.source.File(PATH) makes a source over the file PATH, which must exist
    %   (recon:source:notFound). Each read opens the file, seeks and reads, so nothing stays open
    %   and a file still being written can be read again as it grows.
    %
    %   File methods:
    %     read      - BYTES = read(S, OFFSET, N): up to N bytes from the 0-based OFFSET
    %     readAll   - every byte of the file
    %     byteCount - the file's current size
    %
    %   See also recon.source.from, recon.source.Memory, recon.source.Url.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Path
    end

    methods
        function s = File(path)
            if isa(path, 'string')
                path = char(path);
            end
            if ~ischar(path) || exist(path, 'file') ~= 2
                error('recon:source:notFound', 'No such file: %s', char(path));
            end
            s.Path = path;
        end

        function bytes = read(s, offset, n)
            %READ  Up to N bytes from the 0-based OFFSET: fewer only where the file ends.
            recon.source.check_range(offset, n);
            bytes = zeros(1, 0, 'uint8');
            if n == 0
                return
            end
            fid = fopen(s.Path, 'r');
            if fid < 0
                error('recon:source:read', 'Cannot open %s', s.Path);
            end
            closer = onCleanup(@() fclose(fid)); %#ok<NASGU> closes the file on return
            % fseek past the end succeeds; fread then returns nothing
            if fseek(fid, offset, 'bof') ~= 0
                return
            end
            bytes = reshape(fread(fid, n, '*uint8'), 1, []);
        end

        function bytes = readAll(s)
            %READALL  Every byte of the file.
            bytes = read(s, 0, byteCount(s));
        end

        function n = byteCount(s)
            %BYTECOUNT  The file's current size in bytes.
            % (dir is slow in Octave: it formats dates)
            fid = fopen(s.Path, 'r');
            if fid < 0
                error('recon:source:notFound', 'No such file: %s', s.Path);
            end
            fseek(fid, 0, 'eof');
            n = ftell(fid);
            fclose(fid);
        end
    end
end

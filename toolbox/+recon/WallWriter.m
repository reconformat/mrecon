classdef WallWriter < handle
    %WALLWRITER  Writes a wall file: a header, then entries appended as they come.
    %   W = recon.WallWriter(PATH, 'Metadata', M, 'FlushBytes', N) writes a wall at PATH.
    %   Declare its tables and objects, call finalize (which writes the header), then add rows
    %   and fields. Entries are buffered until N bytes wait (default 65536; 0 writes each at
    %   once) and on flush and close, so the file can be read, and followed with
    %   recon.Wall/refresh, while it is written.
    %
    %   Example:
    %     w = recon.WallWriter('run.wll');
    %     t = w.addTable('run');
    %     t.addSignal('time');
    %     t.addSignal('x', 'Metadata', struct('units', 'm'));
    %     t.addAlias('minus_x', 'x', 'Transform', 'inv');
    %     w.finalize();
    %     t.addRow([0 1.5]);
    %     t.addRows([0.1 1.6; 0.2 1.7]);   % many rows at once
    %     w.close();
    %
    %   WallWriter methods:
    %     addTable  - declares a table (recon.WallTableWriter)
    %     addObject - declares an object (recon.WallObjectWriter)
    %     finalize  - writes the header; nothing more can be declared
    %     flush     - writes the buffered entries to the file
    %     close     - flushes and closes the file (finalizing first if need be)
    %
    %   See also recon.WallTableWriter, recon.MeldWriter, recon.openWall.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Path
        State = 'defining'
    end

    properties (Access = private)
        Metadata
        Tables = cell(1, 0)
        Objects = cell(1, 0)
        Names = cell(1, 0)
        Pending = cell(1, 0)
        PendingBytes = 0
        FlushBytes = 65536
    end

    methods
        function w = WallWriter(path, varargin)
            opts = recon.internal.writer_options(varargin, {'Metadata', 'FlushBytes'});
            w.Path = char(path);
            w.Metadata = recon.internal.check_metadata(opts.Metadata, 'the file');
            if ~isempty(opts.FlushBytes)
                w.FlushBytes = double(opts.FlushBytes);
            end
        end

        function t = addTable(w, name, varargin)
            %ADDTABLE  Declares a table; returns its recon.WallTableWriter.
            checkDefining(w);
            name = claim(w, name);
            t = recon.WallTableWriter(w, name, varargin{:});
            w.Tables{end + 1} = t;
        end

        function o = addObject(w, name, varargin)
            %ADDOBJECT  Declares an object; returns its recon.WallObjectWriter.
            checkDefining(w);
            name = claim(w, name);
            o = recon.WallObjectWriter(w, name, varargin{:});
            w.Objects{end + 1} = o;
        end

        function finalize(w)
            %FINALIZE  Writes the header. Rows and fields can be added after it.
            checkDefining(w);
            h = header(w);
            put(w, 'w', [uint8('recon:wall:v01'), be32(numel(h)), h]);
            w.State = 'writing';
        end

        function flush(w)
            %FLUSH  Writes the buffered entries to the file.
            checkWriting(w);
            send(w);
        end

        function close(w)
            %CLOSE  Flushes and closes the file, finalizing first if need be.
            if strcmp(w.State, 'closed')
                return
            end
            if strcmp(w.State, 'defining')
                finalize(w);
            end
            send(w);
            w.State = 'closed';
        end

        function delete(w)
            % Buffered entries are not lost when the writer is cleared without close
            if strcmp(w.State, 'writing')
                try
                    send(w);
                catch
                end
            end
        end
    end

    methods (Hidden)
        function checkDefining(w)
            if ~strcmp(w.State, 'defining')
                error('recon:writer:state', 'The file is finalized: nothing more can be declared');
            end
        end

        function checkWriting(w)
            if strcmp(w.State, 'defining')
                error('recon:writer:state', 'Call finalize before writing data');
            elseif strcmp(w.State, 'closed')
                error('recon:writer:state', 'The file is closed');
            end
        end

        function entries(w, bytes)
            % Queues complete entries (each with its length) for the file
            w.Pending{end + 1} = bytes;
            w.PendingBytes = w.PendingBytes + numel(bytes);
            if w.PendingBytes >= w.FlushBytes
                send(w);
            end
        end
    end

    methods (Access = private)
        function name = claim(w, name)
            name = recon.internal.check_name(name, 'table or object');
            if any(strcmp(name, w.Names))
                error('recon:writer:name', 'The file already has a table or object "%s"', name);
            end
            w.Names{end + 1} = name;
        end

        function send(w)
            if w.PendingBytes == 0
                return
            end
            put(w, 'a', [w.Pending{:}]);
            w.Pending = cell(1, 0);
            w.PendingBytes = 0;
        end

        function put(w, mode, bytes)
            % Opened and closed for each write, so what is written is in the file for readers
            % (MATLAB has no fflush)
            fid = fopen(w.Path, mode);
            if fid < 0
                error('recon:writer:open', 'Cannot write %s', w.Path);
            end
            fwrite(fid, bytes, 'uint8');
            fclose(fid);
        end

        function h = header(w)
            % fmeta, tmeta and vmeta are always written: older readers require them
            mp = @recon.internal.msgpack_header;
            enc = @recon.msgpack.encode;
            parts = {mp('map', 3), enc('fmeta'), recon.internal.metadata_bytes(w.Metadata), ...
                enc('tabs'), mp('map', numel(w.Tables))};
            for k = 1:numel(w.Tables)
                t = w.Tables{k};
                als = cell(1, numel(t.Aliases));
                for j = 1:numel(t.Aliases)
                    if isempty(t.AliasTransform{j})
                        als{j} = recon.msgpack.Map({'s'}, t.AliasOf(j));
                    else
                        als{j} = recon.msgpack.Map({'s', 't'}, ...
                            {t.AliasOf{j}, t.AliasTransform{j}});
                    end
                end
                parts = [parts, {enc(t.Name), mp('map', 4), enc('sigs'), enc(t.Signals), ...
                    enc('als'), enc(recon.msgpack.Map(t.Aliases, als)), enc('tmeta'), ...
                    metadataBytes(t), enc('vmeta'), vmetaBytes(t)}]; %#ok<AGROW>
            end
            parts = [parts, {enc('objs'), mp('map', numel(w.Objects))}];
            for k = 1:numel(w.Objects)
                o = w.Objects{k};
                parts = [parts, {enc(o.Name), recon.internal.metadata_bytes(o.Metadata)}]; %#ok<AGROW>
            end
            h = [parts{:}];
        end
    end
end

function b = be32(n)
b = uint8(mod(floor(n ./ 2 .^ [24 16 8 0]), 256));
end

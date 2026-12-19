classdef MeldWriter < handle
    %MELDWRITER  Writes a meld file: a header, then a block per signal and object.
    %   M = recon.MeldWriter(PATH, 'Metadata', MAP) writes a meld at PATH. Declare its tables
    %   and objects, call finalize (which writes the header with 9-byte placeholders where the
    %   blocks' offsets and lengths go), write each signal's values and each object's fields
    %   once, then close, which rewrites the header in place with the real offsets: same
    %   length, so no padding and no 4 GiB limit (6.1). An interrupted file reads as missing
    %   data (6.4). Aliases share their signal's block, with their transform (5.3.3).
    %
    %   Example:
    %     m = recon.MeldWriter('run.mld');
    %     t = m.addTable('run');
    %     t.addSignal('time');
    %     t.addSignal('x');
    %     t.addAlias('minus_x', 'x', 'Transform', 'inv');
    %     m.finalize();
    %     t.write('time', 0:0.1:1);
    %     t.write('x', sin(0:0.1:1));
    %     m.close();
    %
    %   MeldWriter methods:
    %     addTable  - declares a table (recon.MeldTableWriter)
    %     addObject - declares an object (recon.MeldObjectWriter)
    %     finalize  - writes the header; nothing more can be declared
    %     close     - rewrites the header and closes the file; close('AllowMissing', true)
    %                 leaves signals never written as missing data instead of refusing
    %
    %   See also recon.MeldTableWriter, recon.WallWriter, recon.wall2meld, recon.openMeld.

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
        Fid = -1
        End = 0
        HeaderLength = 0
    end

    methods
        function m = MeldWriter(path, varargin)
            opts = recon.internal.writer_options(varargin, {'Metadata'});
            m.Path = char(path);
            m.Metadata = recon.internal.check_metadata(opts.Metadata, 'the file');
        end

        function t = addTable(m, name, varargin)
            %ADDTABLE  Declares a table; returns its recon.MeldTableWriter.
            checkDefining(m);
            name = claim(m, name);
            t = recon.MeldTableWriter(m, name, varargin{:});
            m.Tables{end + 1} = t;
        end

        function o = addObject(m, name, varargin)
            %ADDOBJECT  Declares an object; returns its recon.MeldObjectWriter.
            checkDefining(m);
            name = claim(m, name);
            o = recon.MeldObjectWriter(m, name, varargin{:});
            m.Objects{end + 1} = o;
        end

        function finalize(m)
            %FINALIZE  Writes the header, with placeholders for the blocks' places.
            checkDefining(m);
            fid = fopen(m.Path, 'w+');
            if fid < 0
                error('recon:writer:open', 'Cannot write %s', m.Path);
            end
            m.Fid = fid;
            h = header(m);
            m.HeaderLength = numel(h);
            fwrite(fid, [uint8('recon:meld:v01'), be32(numel(h)), h], 'uint8');
            m.End = 18 + numel(h);
            m.State = 'writing';
        end

        function close(m, varargin)
            %CLOSE  Rewrites the header with every block's place, and closes the file.
            %   Raises recon:writer:missing if a signal or object was never written, unless
            %   close(M, 'AllowMissing', true); the file is then left as an interrupted writer
            %   leaves it, and closed.
            opts = recon.internal.writer_options(varargin, {'AllowMissing'});
            if strcmp(m.State, 'closed')
                return
            end
            if strcmp(m.State, 'defining')
                finalize(m);
            end
            gaps = missing(m);
            m.State = 'closed';
            if ~isempty(gaps) && ~isequal(opts.AllowMissing, true)
                fclose(m.Fid);
                m.Fid = -1;
                error('recon:writer:missing', 'Never written: %s', strjoin(gaps(1:min(5, end)), ', '));
            end
            h = header(m);
            if numel(h) ~= m.HeaderLength
                fclose(m.Fid);
                m.Fid = -1;
                error('recon:writer:internal', 'The header changed size');
            end
            fseek(m.Fid, 18, 'bof');
            fwrite(m.Fid, h, 'uint8');
            fclose(m.Fid);
            m.Fid = -1;
        end

        function delete(m)
            if m.Fid >= 0
                fclose(m.Fid);
                m.Fid = -1;
            end
        end
    end

    methods (Hidden)
        function checkDefining(m)
            if ~strcmp(m.State, 'defining')
                error('recon:writer:state', 'The file is finalized: nothing more can be declared');
            end
        end

        function checkWriting(m)
            if strcmp(m.State, 'defining')
                error('recon:writer:state', 'Call finalize before writing data');
            elseif strcmp(m.State, 'closed')
                error('recon:writer:state', 'The file is closed');
            end
        end

        function location = block(m, bytes)
            % Writes a data block at the end of the file; returns [offset; length]
            fseek(m.Fid, m.End, 'bof');
            fwrite(m.Fid, bytes, 'uint8');
            location = [m.End; numel(bytes)];
            m.End = m.End + numel(bytes);
        end
    end

    methods (Access = private)
        function name = claim(m, name)
            name = recon.internal.check_name(name, 'table or object');
            if any(strcmp(name, m.Names))
                error('recon:writer:name', 'The file already has a table or object "%s"', name);
            end
            m.Names{end + 1} = name;
        end

        function gaps = missing(m)
            gaps = cell(1, 0);
            for k = 1:numel(m.Tables)
                t = m.Tables{k};
                for j = reshape(find(cellfun('isempty', t.Locations)), 1, [])
                    gaps{end + 1} = [t.Name '.' t.Signals{j}]; %#ok<AGROW>
                end
            end
            for k = 1:numel(m.Objects)
                if isempty(m.Objects{k}.Location)
                    gaps{end + 1} = m.Objects{k}.Name; %#ok<AGROW>
                end
            end
        end

        function h = header(m)
            % fmeta, tmeta, vmeta and comp are always written: older readers require them
            mp = @recon.internal.msgpack_header;
            enc = @recon.msgpack.encode;
            parts = {mp('map', 4), enc('fmeta'), recon.internal.metadata_bytes(m.Metadata), ...
                enc('tabs'), mp('map', numel(m.Tables))};
            for k = 1:numel(m.Tables)
                t = m.Tables{k};
                names = [t.Signals, t.Aliases];
                toff = cell(1, numel(names));
                for j = 1:numel(names)
                    if j <= numel(t.Signals)
                        where = t.Locations{j};
                        text = '';
                    else
                        a = j - numel(t.Signals);
                        where = t.Locations{strcmp(t.AliasOf{a}, t.Signals)};
                        text = t.AliasTransform{a};
                    end
                    if isempty(text)
                        toff{j} = [mp('map', 2), place(where)];
                    else
                        toff{j} = [mp('map', 3), place(where), enc('t'), enc(text)];
                    end
                    toff{j} = [enc(names{j}), toff{j}];
                end
                parts = [parts, {enc(t.Name), mp('map', 4), enc('vars'), enc(names), ...
                    enc('toff'), mp('map', numel(names)), toff{:}, enc('tmeta'), ...
                    metadataBytes(t), enc('vmeta'), vmetaBytes(t)}]; %#ok<AGROW>
            end
            parts = [parts, {enc('objs'), mp('map', numel(m.Objects))}];
            for k = 1:numel(m.Objects)
                o = m.Objects{k};
                parts = [parts, {enc(o.Name), mp('map', 3), place(o.Location), enc('ometa'), ...
                    recon.internal.metadata_bytes(o.Metadata)}]; %#ok<AGROW>
            end
            parts = [parts, {enc('comp'), uint8(194)}];
            h = [parts{:}];
        end
    end
end

function b = place(where)
% "i" and "l": 9-byte uint 64s, or 9-byte placeholders (fixstr "????????") until known
if isempty(where)
    value = uint8([168, repmat(63, 1, 8)]);
    b = [uint8([161 105]), value, uint8([161 108]), value];
else
    b = [uint8([161 105 207]), be64(where(1)), uint8([161 108 207]), be64(where(2))];
end
end

function b = be64(n)
b = typecast(swapbytes(uint64(n)), 'uint8');
end

function b = be32(n)
b = uint8(mod(floor(n ./ 2 .^ [24 16 8 0]), 256));
end

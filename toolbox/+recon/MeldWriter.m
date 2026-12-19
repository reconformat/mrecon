classdef MeldWriter < handle
    %MELDWRITER  Writes a meld file: a header, then a block per signal and object.
    %   M = recon.MeldWriter(PATH, 'Metadata', MAP) writes a meld at PATH. Declare its tables
    %   and objects, call finalize (which writes the header with 9-byte placeholders where the
    %   blocks' offsets and lengths go), write each signal's values and each object's fields
    %   once, then close, which rewrites the header in place with the real offsets: same
    %   length, so no padding and no 4 GiB limit (6.1). An interrupted file reads as missing
    %   data (6.4). Aliases share their signal's block, with their transform (5.3.3).
    %
    %   recon.MeldWriter(PATH, 'Compress', true) stores every block as a gzip member
    %   (comp "gzip", CLARIFICATIONS.md 7.1), compressed by the platform's gzip through a
    %   temporary folder: blocks are kept until 16 MiB are waiting (or close), then compressed
    %   together and written. Columns of float 64 or float 32 are stored with the shuffle filter
    %   (7.7), which makes them compress better, unless 'Shuffle', false. The header is
    %   reserved as if every variable were filtered and rewritten shorter at close, the rest
    %   zero padding (6.2).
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
        Codec = 'none'      % 'none', or 'gzip' with 'Compress', true
        Shuffle = false     % whether float columns are stored with the shuffle filter
    end

    properties (Access = private)
        Metadata
        Tables = cell(1, 0)
        Objects = cell(1, 0)
        Names = cell(1, 0)
        Fid = -1
        End = 0
        HeaderLength = 0
        Places = zeros(2, 0)     % each block's offset and length, NaN until written
        Pending = cell(1, 0)     % blocks waiting to be compressed
        PendingIds = zeros(1, 0)
        PendingBytes = 0
        FlushBytes = 16 * 2 ^ 20
    end

    methods
        function m = MeldWriter(path, varargin)
            opts = recon.internal.writer_options(varargin, {'Metadata', 'Compress', 'Shuffle'});
            m.Path = char(path);
            m.Metadata = recon.internal.check_metadata(opts.Metadata, 'the file');
            compress = opts.Compress;
            if ischar(compress) && strcmpi(compress, 'gzip')
                compress = true;
            end
            if isempty(compress) || isequal(compress, false) || ...
                    (ischar(compress) && strcmpi(compress, 'none'))
                compress = false;
            elseif ~isequal(compress, true)
                error('recon:arguments', 'Compress is true, false, ''gzip'' or ''none''');
            end
            if compress
                m.Codec = 'gzip';
            end
            shuffle = opts.Shuffle;
            if isempty(shuffle)
                shuffle = compress;
            elseif ~(isscalar(shuffle) && (islogical(shuffle) || isnumeric(shuffle)))
                error('recon:arguments', 'Shuffle is true or false');
            end
            if shuffle && ~compress
                error('recon:arguments', 'The shuffle filter needs ''Compress'', true (7.7)');
            end
            m.Shuffle = logical(shuffle);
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
            h = header(m, true);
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
            if ~isempty(m.Pending)
                try
                    flush(m);
                catch e
                    fclose(m.Fid);
                    m.Fid = -1;
                    m.State = 'closed';
                    rethrow(e);
                end
            end
            gaps = missing(m);
            m.State = 'closed';
            if ~isempty(gaps) && ~isequal(opts.AllowMissing, true)
                fclose(m.Fid);
                m.Fid = -1;
                error('recon:writer:missing', 'Never written: %s', strjoin(gaps(1:min(5, end)), ', '));
            end
            h = header(m, false);
            if numel(h) > m.HeaderLength
                fclose(m.Fid);
                m.Fid = -1;
                error('recon:writer:internal', 'The header outgrew its reservation');
            end
            % A shorter header leaves zero padding before the first block (6.2, 6.3)
            fseek(m.Fid, 14, 'bof');
            fwrite(m.Fid, [be32(numel(h)), h, zeros(1, m.HeaderLength - numel(h), 'uint8')], ...
                'uint8');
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

        function id = block(m, bytes)
            % Writes a data block at the end of the file, or keeps it to compress; returns its
            % number (its place is Places(:, id) once written)
            id = size(m.Places, 2) + 1;
            m.Places(:, id) = NaN;
            if strcmp(m.Codec, 'none')
                put(m, id, bytes);
                return
            end
            m.Pending{end + 1} = bytes;
            m.PendingIds(end + 1) = id;
            m.PendingBytes = m.PendingBytes + numel(bytes);
            if m.PendingBytes >= m.FlushBytes
                flush(m);
            end
        end
    end

    methods (Access = private)
        function put(m, id, bytes)
            fseek(m.Fid, m.End, 'bof');
            fwrite(m.Fid, bytes, 'uint8');
            m.Places(:, id) = [m.End; numel(bytes)];
            m.End = m.End + numel(bytes);
        end

        function flush(m)
            % Compresses the waiting blocks together and writes them
            blocks = recon.internal.gzip_blocks(m.Pending);
            ids = m.PendingIds;
            m.Pending = cell(1, 0);
            m.PendingIds = zeros(1, 0);
            m.PendingBytes = 0;
            for k = 1:numel(ids)
                put(m, ids(k), blocks{k});
            end
        end

        function where = placeOf(m, id)
            if isempty(id) || any(isnan(m.Places(:, id)))
                where = [];
            else
                where = m.Places(:, id);
            end
        end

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

        function h = header(m, reserve)
            % fmeta, tmeta, vmeta and comp are always written: older readers require them.
            % RESERVE: as long as the header can get (every variable filtered when shuffling)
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
                        s = j;
                        text = '';
                    else
                        a = j - numel(t.Signals);
                        s = find(strcmp(t.AliasOf{a}, t.Signals), 1);
                        text = t.AliasTransform{a};
                    end
                    where = placeOf(m, t.Locations{s});
                    entry = place(where);
                    nkeys = 2;
                    if ~isempty(text)
                        entry = [entry, enc('t'), enc(text)]; %#ok<AGROW>
                        nkeys = nkeys + 1;
                    end
                    % An alias carries its signal's filter, as it shares its block (7.7)
                    if m.Shuffle && (reserve || t.Filtered(s))
                        entry = [entry, uint8([161 102 167]), uint8('shuffle')]; %#ok<AGROW>
                        nkeys = nkeys + 1;
                    end
                    toff{j} = [mp('map', nkeys), entry];
                    toff{j} = [enc(names{j}), toff{j}];
                end
                parts = [parts, {enc(t.Name), mp('map', 4), enc('vars'), enc(names), ...
                    enc('toff'), mp('map', numel(names)), toff{:}, enc('tmeta'), ...
                    metadataBytes(t), enc('vmeta'), vmetaBytes(t)}]; %#ok<AGROW>
            end
            parts = [parts, {enc('objs'), mp('map', numel(m.Objects))}];
            for k = 1:numel(m.Objects)
                o = m.Objects{k};
                parts = [parts, {enc(o.Name), mp('map', 3), place(placeOf(m, o.Location)), ...
                    enc('ometa'), recon.internal.metadata_bytes(o.Metadata)}]; %#ok<AGROW>
            end
            if strcmp(m.Codec, 'gzip')
                parts = [parts, {enc('comp'), enc('gzip')}];
            else
                parts = [parts, {enc('comp'), uint8(194)}];
            end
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

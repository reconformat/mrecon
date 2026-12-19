classdef MeldReader < handle
    %MELDREADER  A meld file open for reading (made by recon.openMeld).
    %
    %   MeldReader properties:
    %     Format      - 'meld'
    %     Metadata    - the file metadata (fmeta), a recon.msgpack.Map
    %     Codec       - how the data blocks are stored (comp, section 7): 'none', 'gzip',
    %                   'bzip2', or for a codec this reader does not know, its name (a
    %                   string comp) or '?' (any other value)
    %     Compressed  - true unless Codec is 'none'
    %     TableNames  - 1xN cell of table names, in header order
    %     ObjectNames - 1xN cell of object names, in header order
    %
    %   MeldReader methods:
    %     table      - a table by name (recon.MeldTable)
    %     object     - an object by name (recon.MeldObject)
    %     tableOf    - the table holding a variable, or [] if none does
    %     clearCache - drops the decoded columns kept for reuse
    %
    %   gzip blocks (comp "gzip") are read, and the shuffle filter (7.7) undone: the blocks a
    %   columns call needs are decompressed together, in one temporary-folder round trip
    %   through the platform's gunzip (recon.internal.gunzip_blocks), so read many variables
    %   with columns rather than one data call each. A bzip2 meld's header (names and
    %   metadata) is readable, but reading its data raises recon:data:compressed: MATLAB and
    %   Octave have no bzip2 decoder (CLARIFICATIONS.md 7.4, 7.6, PLAN.md D9); convert it with
    %   pyrecon or tsrecon first. Any other comp is a codec no reader knows (7.5): the header
    %   opens and data raises recon:data:codec. A filter other than "shuffle", or one in a
    %   file whose comp is not a string, raises recon:data:filter; a corrupt gzip block
    %   recon:data:corrupt.
    %
    %   See also recon.openMeld, recon.MeldTable, recon.MeldObject.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Format = 'meld'
        Metadata
        Codec = 'none'
        Compressed = false
        TableNames = cell(1, 0)
        ObjectNames = cell(1, 0)
    end

    properties (SetAccess = private, Hidden)
        Source
        DataStart = 0
        Tables = cell(1, 0)
        Objects = cell(1, 0)
        CacheLimit = 64 * 2 ^ 20
        CacheKeys = cell(1, 0)
        CacheValues = cell(1, 0)
        CacheSizes = zeros(1, 0)
        Warned = cell(1, 0)
    end

    methods
        function m = MeldReader(source, varargin)
            for k = 1:2:numel(varargin)
                switch lower(varargin{k})
                    case 'cachebytes'
                        m.CacheLimit = double(varargin{k + 1});
                    otherwise
                        error('recon:arguments', 'Unknown option "%s"', varargin{k});
                end
            end
            m.Source = source;
            [header, m.DataStart] = recon.internal.read_header(source, 'recon:meld:v01');
            m.Metadata = recon.internal.metadata_of(header.get('fmeta', []));
            m.Codec = codec_of(header.get('comp', []));
            m.Compressed = ~strcmp(m.Codec, 'none');
            tabs = recon.internal.as_map(header.get('tabs', []));
            m.TableNames = tabs.Keys;
            m.Tables = cell(1, count(tabs));
            for k = 1:count(tabs)
                m.Tables{k} = recon.MeldTable(m, tabs.Keys{k}, tabs.Values{k});
            end
            objs = recon.internal.as_map(header.get('objs', []));
            m.ObjectNames = objs.Keys;
            m.Objects = cell(1, count(objs));
            for k = 1:count(objs)
                m.Objects{k} = recon.MeldObject(m, objs.Keys{k}, objs.Values{k});
            end
        end

        function t = table(m, name)
            %TABLE  A table by name.
            k = find(strcmp(char(name), m.TableNames), 1);
            if isempty(k)
                error('recon:name:unknown', 'The file has no table "%s"', char(name));
            end
            t = m.Tables{k};
        end

        function o = object(m, name)
            %OBJECT  An object by name.
            k = find(strcmp(char(name), m.ObjectNames), 1);
            if isempty(k)
                error('recon:name:unknown', 'The file has no object "%s"', char(name));
            end
            o = m.Objects{k};
        end

        function t = tableOf(m, variable)
            %TABLEOF  The table holding VARIABLE, or [] if none does.
            t = [];
            for k = 1:numel(m.Tables)
                if has(m.Tables{k}, variable)
                    t = m.Tables{k};
                    return
                end
            end
        end

        function clearCache(m)
            %CLEARCACHE  Drops the decoded columns kept for reuse.
            m.CacheKeys = cell(1, 0);
            m.CacheValues = cell(1, 0);
            m.CacheSizes = zeros(1, 0);
        end

        function disp(m)
            fprintf('  recon.MeldReader: %d tables, %d objects%s\n', numel(m.TableNames), ...
                numel(m.ObjectNames), ifelse(m.Compressed, [' (' m.Codec ')'], ''));
            for k = 1:numel(m.Tables)
                fprintf('    %s: %d variables\n', m.TableNames{k}, numel(m.Tables{k}.Variables));
            end
        end
    end

    methods (Hidden)
        function columns = readColumns(m, blocks, filters)
            % The untransformed columns of the blocks (a 2xN array of offsets and lengths;
            % FILTERS per block: 0 none, 1 shuffle, -1 one this reader cannot undo), from the
            % cache or read; blocks lying close together are read in one request, and gzip
            % blocks decompressed together.
            n = size(blocks, 2);
            if nargin < 3
                filters = zeros(1, n);
            end
            keys = cell(1, n);
            for k = 1:n
                keys{k} = sprintf('%d:%d:%d', blocks(1, k), blocks(2, k), filters(k));
            end
            % Each distinct block once (aliases share their signal's)
            [ukeys, first, which] = unique(keys);
            ublocks = blocks(:, first);
            ufilters = filters(first);
            ucolumns = cell(1, numel(ukeys));
            [cached, where] = ismember(ukeys, m.CacheKeys);
            ucolumns(cached) = m.CacheValues(where(cached));
            if all(cached)
                columns = ucolumns(which);
                return
            end
            checkCodec(m);
            if any(ufilters(~cached) < 0)
                error('recon:data:filter', ['A variable has a filter this reader cannot ' ...
                    'undo: only "shuffle", and only with a string comp (7.7)']);
            end
            idx = find(~cached);
            raw = cell(1, numel(ukeys));
            blocks = ublocks;
            [~, order] = sort(blocks(1, idx));
            idx = idx(order);
            gap = 16384;
            r = 1;
            while r <= numel(idx)
                % A run of blocks within GAP bytes of each other
                s = r;
                last = blocks(1, idx(r)) + blocks(2, idx(r));
                while s < numel(idx) && blocks(1, idx(s + 1)) <= last + gap
                    s = s + 1;
                    last = max(last, blocks(1, idx(s)) + blocks(2, idx(s)));
                end
                run = idx(r:s);
                start = blocks(1, run(1));
                for k = run
                    if blocks(1, k) < m.DataStart
                        error('recon:format:block', ...
                            'A block at %d lies inside the header (1.3.3)', blocks(1, k));
                    end
                end
                bytes = reshape(m.Source.read(start, last - start), 1, []);
                if numel(bytes) < last - start
                    error('recon:format:truncated', ...
                        'A block runs past the end of the file, at %d (1.3.3)', ...
                        start + numel(bytes));
                end
                for k = run
                    from = blocks(1, k) - start + 1;
                    raw{k} = bytes(from:from + blocks(2, k) - 1);
                end
                r = s + 1;
            end
            if strcmp(m.Codec, 'gzip')
                raw(idx) = recon.internal.gunzip_blocks(raw(idx));
            end
            for k = idx
                if ufilters(k) == 1
                    raw{k} = recon.internal.shuffle(raw{k}, true);
                end
                ucolumns{k} = decodeColumn(raw{k});
                remember(m, ukeys{k}, ucolumns{k}, numel(raw{k}));
                raw{k} = [];
            end
            columns = ucolumns(which);
        end

        function value = readValue(m, block)
            % One block decoded as any value (an object's fields; objects are never filtered)
            checkCodec(m);
            if block(1) < m.DataStart
                error('recon:format:block', 'A block at %d lies inside the header (1.3.3)', ...
                    block(1));
            end
            bytes = reshape(m.Source.read(block(1), block(2)), 1, []);
            if numel(bytes) < block(2)
                error('recon:format:truncated', 'A block runs past the end of the file (1.3.3)');
            end
            if strcmp(m.Codec, 'gzip')
                bytes = recon.internal.gunzip_blocks({bytes});
                bytes = bytes{1};
            end
            value = recon.msgpack.decode(bytes);
        end

        function tf = stringComp(m)
            % Whether comp is a string, as filters need (7.7)
            tf = ~any(strcmp(m.Codec, {'none', 'bzip2', '?'}));
        end

        function warnOnce(m, key, id, text)
            if ~any(strcmp(key, m.Warned))
                m.Warned{end + 1} = key;
                warning(id, '%s', text);
            end
        end
    end

    methods (Access = private)
        function checkCodec(m)
            switch m.Codec
                case {'none', 'gzip'}
                case 'bzip2'
                    error('recon:data:compressed', ['The data of a bzip2-compressed meld ' ...
                        'cannot be read here: MATLAB and Octave have no bzip2 decoder (7.4, ' ...
                        '7.6). Its header is readable; convert it with pyrecon or tsrecon ' ...
                        'to read the data.']);
                otherwise
                    error('recon:data:codec', ['The data blocks are stored with codec "%s", ' ...
                        'which this reader does not know (7.5). Its header is readable.'], ...
                        m.Codec);
            end
        end

        function remember(m, key, column, nbytes)
            if nbytes > m.CacheLimit
                return
            end
            while sum(m.CacheSizes) + nbytes > m.CacheLimit && ~isempty(m.CacheSizes)
                m.CacheKeys(1) = [];
                m.CacheValues(1) = [];
                m.CacheSizes(1) = [];
            end
            m.CacheKeys{end + 1} = key;
            m.CacheValues{end + 1} = column;
            m.CacheSizes(end + 1) = nbytes;
        end
    end
end

function column = decodeColumn(bytes)
try
    [column, next] = recon.msgpack.unpack_column(bytes, 1);
catch e
    if strcmp(e.identifier, 'recon:msgpack:notArray')
        error('recon:format:column', 'A variable''s block is not a msgpack array (5.3.4)');
    end
    rethrow(e);
end
if next <= numel(bytes)
    error('recon:format:column', '%d bytes follow a variable''s values in its block', ...
        numel(bytes) - next + 1);
end
end

function codec = codec_of(comp)
% CLARIFICATIONS.md 7.1 and 7.5: absent, nil or false is uncompressed, true bzip2, a string a
% codec by name ("gzip" the one this reader decodes), anything else unknown
if ischar(comp)
    codec = comp;
    if any(strcmp(codec, {'none', 'bzip2', '?'}))
        codec = ['"' codec '"'];   % names of the other cases, not codecs
    end
elseif islogical(comp) && isscalar(comp)
    if comp
        codec = 'bzip2';
    else
        codec = 'none';
    end
elseif isempty(comp) && isnumeric(comp)
    codec = 'none';   % nil (3.3)
else
    codec = '?';
end
end

function out = ifelse(c, a, b)
if c
    out = a;
else
    out = b;
end
end

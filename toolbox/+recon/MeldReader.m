classdef MeldReader < handle
    %MELDREADER  A meld file open for reading (made by recon.openMeld).
    %
    %   MeldReader properties:
    %     Format      - 'meld'
    %     Metadata    - the file metadata (fmeta), a recon.msgpack.Map
    %     Compressed  - true if the data blocks are bzip2 streams (comp, section 7)
    %     TableNames  - 1xN cell of table names, in header order
    %     ObjectNames - 1xN cell of object names, in header order
    %
    %   MeldReader methods:
    %     table      - a table by name (recon.MeldTable)
    %     object     - an object by name (recon.MeldObject)
    %     tableOf    - the table holding a variable, or [] if none does
    %     clearCache - drops the decoded columns kept for reuse
    %
    %   A compressed meld's header (names and metadata) is readable, but reading its data raises
    %   recon:data:compressed: MATLAB and Octave have no bzip2 decoder (CLARIFICATIONS.md 7.4,
    %   PLAN.md D9). Convert it with pyrecon or tsrecon first.
    %
    %   See also recon.openMeld, recon.MeldTable, recon.MeldObject.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Format = 'meld'
        Metadata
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
            m.Compressed = isequal(header.get('comp', false), true);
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
                numel(m.ObjectNames), ifelse(m.Compressed, ' (compressed)', ''));
            for k = 1:numel(m.Tables)
                fprintf('    %s: %d variables\n', m.TableNames{k}, numel(m.Tables{k}.Variables));
            end
        end
    end

    methods (Hidden)
        function columns = readColumns(m, blocks)
            % The untransformed columns of the blocks (a 2xN array of offsets and lengths),
            % from the cache or read; blocks lying close together are read in one request.
            n = size(blocks, 2);
            keys = cell(1, n);
            for k = 1:n
                keys{k} = sprintf('%d:%d', blocks(1, k), blocks(2, k));
            end
            % Each distinct block once (aliases share their signal's)
            [ukeys, first, which] = unique(keys);
            ublocks = blocks(:, first);
            ucolumns = cell(1, numel(ukeys));
            [cached, where] = ismember(ukeys, m.CacheKeys);
            ucolumns(cached) = m.CacheValues(where(cached));
            if all(cached)
                columns = ucolumns(which);
                return
            end
            if m.Compressed
                error('recon:data:compressed', ['The data of a compressed meld cannot be ' ...
                    'read here: MATLAB and Octave have no bzip2 decoder (7.4). Its header ' ...
                    'is readable; convert it with pyrecon or tsrecon to read the data.']);
            end
            idx = find(~cached);
            blocks = ublocks;
            keys = ukeys;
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
                    ucolumns{k} = decodeColumn(bytes(from:from + blocks(2, k) - 1));
                    remember(m, keys{k}, ucolumns{k}, blocks(2, k));
                end
                r = s + 1;
            end
            columns = ucolumns(which);
        end

        function value = readValue(m, block)
            % One block decoded as any value (an object's fields)
            if m.Compressed
                error('recon:data:compressed', ['The data of a compressed meld cannot be ' ...
                    'read here: MATLAB and Octave have no bzip2 decoder (7.4).']);
            end
            if block(1) < m.DataStart
                error('recon:format:block', 'A block at %d lies inside the header (1.3.3)', ...
                    block(1));
            end
            bytes = m.Source.read(block(1), block(2));
            if numel(bytes) < block(2)
                error('recon:format:truncated', 'A block runs past the end of the file (1.3.3)');
            end
            value = recon.msgpack.decode(reshape(bytes, 1, []));
        end

        function warnOnce(m, key, id, text)
            if ~any(strcmp(key, m.Warned))
                m.Warned{end + 1} = key;
                warning(id, '%s', text);
            end
        end
    end

    methods (Access = private)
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

function out = ifelse(c, a, b)
if c
    out = a;
else
    out = b;
end
end

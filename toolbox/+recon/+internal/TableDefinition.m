classdef TableDefinition < handle
    %TABLEDEFINITION  What wall and meld table writers share: signals, aliases, metadata.
    %   Not public API: use recon.WallTableWriter and recon.MeldTableWriter.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = protected)
        Name
        Signals = cell(1, 0)
        Aliases = cell(1, 0)
    end

    properties (SetAccess = protected, Hidden)
        File
        Metadata
        AliasOf = cell(1, 0)
        AliasTransform = cell(1, 0)
        SignalMeta = cell(1, 0)
        AliasMeta = cell(1, 0)
        Float32 = false(1, 0)
    end

    methods
        function t = TableDefinition(file, name, varargin)
            t.File = file;
            t.Name = name;
            opts = recon.internal.writer_options(varargin, {'Metadata'});
            t.Metadata = recon.internal.check_metadata(opts.Metadata, ['table ' name]);
        end

        function t = addSignal(t, name, varargin)
            %ADDSIGNAL  Declares a signal: a column of values, written in declaration order.
            %   addSignal(T, NAME, 'Metadata', M, 'Float32', TF). With 'Float32' true its numbers
            %   are written as float 32; otherwise single values are widened to float 64 (2.2.2).
            %   Returns T, so calls can be chained.
            checkDefining(t.File);
            opts = recon.internal.writer_options(varargin, {'Metadata', 'Float32'});
            name = claim(t, name);
            t.Signals{end + 1} = name;
            t.SignalMeta{end + 1} = recon.internal.check_metadata(opts.Metadata, ...
                [t.Name '.' name]);
            t.Float32(end + 1) = isequal(opts.Float32, true);
        end

        function t = addAlias(t, name, of, varargin)
            %ADDALIAS  Declares an alias: a signal's values with a transform applied (5.2, 8).
            %   addAlias(T, NAME, OF, 'Transform', TEXT, 'Metadata', M). OF must be a signal of
            %   the table, not an alias (5.2.1); TEXT is 'inv', 'aff(S,O)' or '' for none.
            checkDefining(t.File);
            opts = recon.internal.writer_options(varargin, {'Metadata', 'Transform'});
            of = char(of);
            if ~any(strcmp(of, t.Signals))
                error('recon:writer:alias', '%s.%s: "%s" is not a signal of the table (5.2.1)', ...
                    t.Name, char(name), of);
            end
            text = opts.Transform;
            if isempty(text)
                text = '';
            end
            if isa(text, 'string')
                text = char(text);
            end
            if ~ischar(text)
                error('recon:transform:invalid', 'A transform is text, such as ''inv''');
            end
            recon.transform.parse(text);   % refuses an invalid one (8.1)
            if isempty(strrep(text, ' ', ''))
                text = '';
            end
            name = claim(t, name);
            t.Aliases{end + 1} = name;
            t.AliasOf{end + 1} = of;
            t.AliasTransform{end + 1} = text;
            t.AliasMeta{end + 1} = recon.internal.check_metadata(opts.Metadata, ...
                [t.Name '.' name]);
        end
    end

    methods (Hidden)
        function b = vmetaBytes(t)
            % vmeta: the variables that were given metadata
            names = [t.Signals, t.Aliases];
            metas = [t.SignalMeta, t.AliasMeta];
            given = ~cellfun('isempty', metas);
            b = recon.msgpack.encode(recon.msgpack.Map(names(given), metas(given)));
        end

        function b = metadataBytes(t)
            b = recon.internal.metadata_bytes(t.Metadata);
        end

        function v = prepare(t, k, v)
            % A value of signal K as it is written: float 32 only when asked, uint8 not as bin
            if isnumeric(v) && ~iscell(v)
                if t.Float32(k) && isfloat(v)
                    v = single(v);
                elseif isa(v, 'single')
                    v = double(v);
                elseif isa(v, 'uint8')
                    v = uint16(v);
                end
            end
        end
    end

    methods (Access = private)
        function name = claim(t, name)
            name = recon.internal.check_name(name, 'variable');
            if any(strcmp(name, [t.Signals, t.Aliases]))
                error('recon:writer:name', 'Table "%s" already has a variable "%s"', t.Name, name);
            end
        end
    end
end

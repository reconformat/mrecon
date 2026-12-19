classdef MeldTable < handle
    %MELDTABLE  One table of a meld file (from recon.MeldReader's table method).
    %
    %   MeldTable properties:
    %     Name      - the table's name
    %     Metadata  - the table metadata (tmeta), a recon.msgpack.Map
    %     Variables - 1xN cell of variable names (signals and aliases alike), in vars order
    %
    %   MeldTable methods:
    %     has              - whether the table has a variable
    %     variableMetadata - a variable's metadata (its vmeta entry)
    %     transform        - a variable's transform text, '' for none
    %     isAvailable      - whether a variable's data was written (6.4)
    %     data             - a variable's values, transformed (8.2)
    %     numbers          - a variable's values as doubles, nil as NaN
    %     columns          - several variables' values, reading nearby blocks together
    %
    %   data returns an N-by-1 column: double when every value is a number a double holds
    %   exactly, int64 or uint64 for integers beyond 2^53, logical for booleans, and a cell
    %   otherwise. A meld does not record which variables are aliases (5.3.3): an alias shares
    %   its signal's block, which is decoded once and kept.
    %
    %   See also recon.MeldReader.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Name
        Metadata
        Variables = cell(1, 0)
    end

    properties (Access = private)
        Reader
        Entries   % each variable's toff entry, a map (empty if it has none)
        VMeta
    end

    methods
        function t = MeldTable(reader, name, spec)
            t.Reader = reader;
            t.Name = name;
            spec = recon.internal.as_map(spec);
            t.Metadata = recon.internal.metadata_of(spec.get('tmeta', []));
            vars = spec.get('vars', cell(1, 0));
            if ~iscell(vars) || ~all(cellfun(@ischar, vars))
                error('recon:format:header', 'Table "%s" has no list of variable names', name);
            end
            t.Variables = reshape(vars, 1, []);
            toff = recon.internal.as_map(spec.get('toff', []));
            t.Entries = repmat({recon.msgpack.Map()}, 1, numel(vars));
            [found, where] = ismember(t.Variables, toff.Keys);
            t.Entries(found) = cellfun(@recon.internal.as_map, toff.Values(where(found)), ...
                'UniformOutput', false);
            t.VMeta = recon.internal.as_map(spec.get('vmeta', []));
        end

        function tf = has(t, variable)
            %HAS  Whether the table has VARIABLE.
            tf = any(strcmp(char(variable), t.Variables));
        end

        function m = variableMetadata(t, variable)
            %VARIABLEMETADATA  A variable's metadata: its vmeta entry, an empty map if none.
            check(t, variable);
            m = recon.internal.metadata_of(t.VMeta.get(char(variable), []));
        end

        function text = transform(t, variable)
            %TRANSFORM  A variable's transform text (its toff entry's t), '' for none.
            entry = t.Entries{index(t, variable)};
            text = entry.get('t', '');
            if ~ischar(text)
                text = '';
            end
        end

        function tf = isAvailable(t, variable)
            %ISAVAILABLE  Whether the header locates the variable's data (6.4).
            tf = ~isempty(block(t, variable, false));
        end

        function values = data(t, variable)
            %DATA  A variable's values, transformed (8.2), as an N-by-1 column.
            %   Raises recon:data:missing when the data was never written (6.4),
            %   recon:data:compressed for a bzip2 file, recon:data:codec for an unknown codec
            %   (7.5), recon:data:filter for an unknown filter (7.7) and recon:data:corrupt for
            %   a gzip block that does not decompress.
            values = columns(t, {variable});
            values = values{1};
        end

        function values = numbers(t, variable)
            %NUMBERS  A variable's values as an N-by-1 double column.
            %   Integers and booleans are converted (integers beyond 2^53 rounded) and nil is
            %   NaN. Raises recon:data:notNumeric for any other value.
            values = recon.internal.to_numbers(data(t, variable), ...
                [t.Name '.' char(variable)]);
        end

        function out = columns(t, variables)
            %COLUMNS  Several variables' values, in the order asked (a 1xN cell).
            %   Blocks within 16 KiB of each other are read in one request, and gzip blocks
            %   are decompressed together: one temporary-folder round trip per call.
            if ischar(variables) || isa(variables, 'string')
                variables = cellstr(variables);
            end
            n = numel(variables);
            out = cell(1, n);
            if n == 0
                return
            end
            blocks = zeros(2, n);
            filters = zeros(1, n);
            for k = 1:n
                blocks(:, k) = block(t, variables{k}, true);
                filters(k) = filterOf(t, variables{k});
            end
            raw = readColumns(t.Reader, blocks, filters);
            out = cell(1, n);
            lengths = zeros(1, n);
            for k = 1:n
                out{k} = recon.internal.present_column(raw{k}, parsed(t, variables{k}));
                lengths(k) = numel(raw{k});
            end
            if any(lengths ~= lengths(1))
                error('recon:format:column', ...
                    'The variables of table "%s" have different lengths (5.3.4)', t.Name);
            end
        end

        function disp(t)
            fprintf('  recon.MeldTable "%s": %d variables\n', t.Name, numel(t.Variables));
        end
    end

    methods (Access = private)
        function check(t, variable)
            index(t, variable);
        end

        function k = index(t, variable)
            k = find(strcmp(char(variable), t.Variables), 1);
            if isempty(k)
                error('recon:name:unknown', 'Table "%s" has no variable "%s"', t.Name, ...
                    char(variable));
            end
        end

        function b = block(t, variable, required)
            b = recon.internal.locate(t.Entries{index(t, variable)});
            if isempty(b) && required
                error('recon:data:missing', ...
                    'The data of %s.%s was never written (6.4)', t.Name, char(variable));
            end
        end

        function f = filterOf(t, variable)
            % 0 no filter, 1 shuffle, -1 a filter this reader cannot undo (7.7)
            entry = t.Entries{index(t, variable)};
            value = entry.get('f', []);
            if isempty(value) && isnumeric(value)
                f = 0;
            elseif ischar(value) && strcmp(value, 'shuffle') && stringComp(t.Reader)
                f = 1;
            else
                f = -1;
            end
        end

        function p = parsed(t, variable)
            text = transform(t, variable);
            try
                p = recon.transform.parse(text);
            catch e
                if ~strcmp(e.identifier, 'recon:transform:invalid')
                    rethrow(e);
                end
                % 8.3: report it, and return the values untransformed
                warnOnce(t.Reader, [t.Name char(0) char(variable)], 'recon:transform:invalid', ...
                    sprintf('%s.%s: %s; reading it untransformed', t.Name, char(variable), ...
                    e.message));
                p = [];
            end
        end
    end
end

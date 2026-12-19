classdef WallTable < handle
    %WALLTABLE  One table of a wall file (from recon.Wall's table method).
    %
    %   WallTable properties:
    %     Name      - the table's name
    %     Metadata  - the table metadata (tmeta), a recon.msgpack.Map
    %     Signals   - 1xN cell of signal names (sigs), in row order
    %     Aliases   - 1xN cell of alias names (als), in header order
    %     Variables - signals then aliases
    %     RowCount  - the number of rows read
    %
    %   WallTable methods:
    %     has              - whether the table has a variable
    %     variableMetadata - a variable's metadata (its vmeta entry)
    %     aliasOf          - the signal an alias refers to, '' for a signal
    %     transform        - an alias's transform text, '' for none
    %     isAvailable      - false for an alias of a name that is not a signal (5.2.1)
    %     data             - a variable's values, transformed (8.2)
    %     numbers          - a variable's values as doubles, nil as NaN
    %     columns          - several variables' values
    %
    %   data returns an N-by-1 column as recon.MeldTable's does: double when every value is a
    %   number a double holds exactly, int64 or uint64 beyond 2^53, logical for booleans, a
    %   cell otherwise.
    %
    %   See also recon.Wall, recon.MeldTable.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Name
        Metadata
        Signals = cell(1, 0)
        Aliases = cell(1, 0)
        Variables = cell(1, 0)
        RowCount = 0
    end

    properties (Access = private)
        AliasSpecs
        VMeta
        Parts      % per signal, the pieces read so far
        Joined     % per signal, the pieces joined (or [] until asked for)
        Warned = cell(1, 0)
    end

    methods
        function t = WallTable(name, spec)
            t.Name = name;
            spec = recon.internal.as_map(spec);
            t.Metadata = recon.internal.metadata_of(spec.get('tmeta', []));
            sigs = spec.get('sigs', cell(1, 0));
            if ~iscell(sigs) || ~all(cellfun(@ischar, sigs))
                error('recon:format:header', 'Table "%s" has no list of signal names', name);
            end
            t.Signals = reshape(sigs, 1, []);
            t.AliasSpecs = recon.internal.as_map(spec.get('als', []));
            keys = t.AliasSpecs.Keys;
            t.Aliases = keys(cellfun(@ischar, keys));
            t.Variables = [t.Signals, t.Aliases];
            t.VMeta = recon.internal.as_map(spec.get('vmeta', []));
            t.Parts = repmat({cell(1, 0)}, 1, numel(t.Signals));
            t.Joined = cell(1, numel(t.Signals));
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

        function s = aliasOf(t, variable)
            %ALIASOF  The signal an alias refers to (its s), '' for a signal.
            check(t, variable);
            s = '';
            if ~any(strcmp(char(variable), t.Signals))
                spec = recon.internal.as_map(t.AliasSpecs.get(char(variable)));
                s = spec.get('s', '');
                if ~ischar(s)
                    s = '';
                end
            end
        end

        function text = transform(t, variable)
            %TRANSFORM  An alias's transform text (its t), '' for none and for signals.
            check(t, variable);
            text = '';
            if ~any(strcmp(char(variable), t.Signals))
                spec = recon.internal.as_map(t.AliasSpecs.get(char(variable)));
                text = spec.get('t', '');
                if ~ischar(text)
                    text = '';
                end
            end
        end

        function tf = isAvailable(t, variable)
            %ISAVAILABLE  Whether the variable has values: false only for an alias whose s is
            %   not a signal of the table (5.2.1).
            check(t, variable);
            tf = signalIndex(t, variable) > 0;
        end

        function values = data(t, variable)
            %DATA  A variable's values, transformed (8.2), as an N-by-1 column.
            %   Raises recon:data:missing for an alias of a name that is not a signal.
            check(t, variable);
            k = signalIndex(t, variable);
            if k == 0
                error('recon:data:missing', ['%s.%s is an alias of "%s", which is not a ' ...
                    'signal of the table (5.2.1)'], t.Name, char(variable), aliasOf(t, variable));
            end
            if isempty(t.Joined{k}) && ~isempty(t.Parts{k})
                t.Joined{k} = recon.internal.concat_columns(t.Parts{k});
                t.Parts{k} = {t.Joined{k}};
            end
            raw = t.Joined{k};
            if isempty(raw)
                raw = zeros(1, 0);
            end
            values = recon.internal.present_column(raw, parsed(t, variable));
        end

        function values = numbers(t, variable)
            %NUMBERS  A variable's values as an N-by-1 double column, nil as NaN.
            %   Raises recon:data:notNumeric for values that are not numbers or booleans.
            values = recon.internal.to_numbers(data(t, variable), [t.Name '.' char(variable)]);
        end

        function out = columns(t, variables)
            %COLUMNS  Several variables' values, in the order asked (a 1xN cell).
            if ischar(variables) || isa(variables, 'string')
                variables = cellstr(variables);
            end
            out = cell(1, numel(variables));
            for k = 1:numel(variables)
                out{k} = data(t, variables{k});
            end
        end

        function disp(t)
            fprintf('  recon.WallTable "%s": %d signals, %d aliases, %d rows\n', t.Name, ...
                numel(t.Signals), numel(t.Aliases), t.RowCount);
        end
    end

    methods (Hidden)
        function values = raw(t, signal)
            % A signal's values as stored: untransformed, typed as decoded (int64 stays int64,
            % float 32 single), as one row
            k = find(strcmp(char(signal), t.Signals), 1);
            if isempty(t.Joined{k}) && ~isempty(t.Parts{k})
                t.Joined{k} = recon.internal.concat_columns(t.Parts{k});
                t.Parts{k} = {t.Joined{k}};
            end
            values = t.Joined{k};
            if isempty(values)
                values = zeros(1, 0);
            end
        end

        function added = append(t, columns)
            % Adds the pieces of each signal from one read of the file
            added = 0;
            if isempty(t.Signals)
                return
            end
            added = numel(columns{1});
            if added == 0
                return
            end
            for k = 1:numel(t.Signals)
                t.Parts{k}{end + 1} = columns{k};
                t.Joined{k} = [];
            end
            t.RowCount = t.RowCount + added;
        end
    end

    methods (Access = private)
        function check(t, variable)
            if ~has(t, variable)
                error('recon:name:unknown', 'Table "%s" has no variable "%s"', t.Name, ...
                    char(variable));
            end
        end

        function k = signalIndex(t, variable)
            name = char(variable);
            k = find(strcmp(name, t.Signals), 1);
            if isempty(k)
                base = aliasOf(t, name);
                k = find(strcmp(base, t.Signals), 1);
                if isempty(k)
                    k = 0;
                end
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
                if ~any(strcmp(char(variable), t.Warned))
                    t.Warned{end + 1} = char(variable);
                    warning('recon:transform:invalid', '%s.%s: %s; reading it untransformed', ...
                        t.Name, char(variable), e.message);
                end
                p = [];
            end
        end
    end
end

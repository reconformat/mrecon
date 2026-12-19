classdef MeldTableWriter < recon.internal.TableDefinition
    %MELDTABLEWRITER  A table of a meld being written (from recon.MeldWriter's addTable).
    %
    %   MeldTableWriter methods:
    %     addSignal - declares a signal ('Metadata', 'Float32' options)
    %     addAlias  - declares an alias of a signal ('Transform', 'Metadata' options)
    %     write     - writes a signal's values, once
    %
    %   See also recon.MeldWriter.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private, Hidden)
        Locations = cell(1, 0)
        Filtered = false(1, 0)   % stored with the shuffle filter (7.7)
        Rows = []
    end

    methods
        function t = MeldTableWriter(file, name, varargin)
            t = t@recon.internal.TableDefinition(file, name, varargin{:});
        end

        function t = addSignal(t, name, varargin)
            %ADDSIGNAL  Declares a signal ('Metadata', 'Float32' options).
            t = addSignal@recon.internal.TableDefinition(t, name, varargin{:});
            t.Locations{end + 1} = [];
            t.Filtered(end + 1) = false;
        end

        function write(t, signal, values)
            %WRITE  Writes a signal's values, once: a numeric or logical vector, or a cell
            %   array. Doubles are written as float 64, single as float 64 unless the signal is
            %   'Float32', integer classes as integers. Every signal of a table has the same
            %   number of values (5.3.4).
            checkWriting(t.File);
            k = find(strcmp(char(signal), t.Signals), 1);
            if isempty(k)
                error('recon:writer:name', '"%s" is not a signal of %s', char(signal), t.Name);
            end
            if ~isempty(t.Locations{k})
                error('recon:writer:written', '%s.%s has been written already', t.Name, ...
                    char(signal));
            end
            if ~(isnumeric(values) || islogical(values) || iscell(values)) ...
                    || (~isempty(values) && ~isvector(values))
                error('recon:writer:values', ...
                    'The values of %s.%s must be a vector or a cell array', t.Name, char(signal));
            end
            if ~isempty(t.Rows) && numel(values) ~= t.Rows
                error('recon:writer:length', ...
                    '%s.%s has %d values, the table''s other signals %d (5.3.4)', t.Name, ...
                    char(signal), numel(values), t.Rows);
            end
            values = reshape(values, 1, []);
            if iscell(values)
                for j = 1:numel(values)
                    values{j} = prepare(t, k, values{j});
                end
            else
                values = prepare(t, k, values);
            end
            if iscell(values) || numel(values) ~= 1
                bytes = recon.msgpack.encode(values);
            else
                % one value is still an array (encode writes a scalar as a scalar)
                bytes = [recon.internal.msgpack_header('array', 1), recon.msgpack.encode(values)];
            end
            % 7.7: a column of floats, all float 64 or all float 32, as byte planes
            filtered = t.File.Shuffle && ~iscell(values) && ~isempty(values) && ...
                (isa(values, 'double') || isa(values, 'single'));
            if filtered
                bytes = recon.internal.shuffle(bytes, false);
            end
            t.Rows = numel(values);
            t.Locations{k} = block(t.File, bytes);
            t.Filtered(k) = filtered;
        end
    end
end

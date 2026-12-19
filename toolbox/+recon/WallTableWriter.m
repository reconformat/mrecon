classdef WallTableWriter < recon.internal.TableDefinition
    %WALLTABLEWRITER  A table of a wall being written (from recon.WallWriter's addTable).
    %
    %   WallTableWriter methods:
    %     addSignal - declares a signal ('Metadata', 'Float32' options)
    %     addAlias  - declares an alias of a signal ('Transform', 'Metadata' options)
    %     addRow    - adds a row: a value for every signal, in declaration order
    %     addRows   - adds several rows from a numeric or logical matrix (one column per
    %                 signal), encoded at once, or from a cell array (one row per row)
    %
    %   Values are written as recon.msgpack.encode writes them: double as float 64, single as
    %   float 64 unless the signal was declared 'Float32', integer classes as integers (uint8
    %   too, not as bin), logical as booleans, char as strings, [] as nil.
    %
    %   See also recon.WallWriter.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    methods
        function t = WallTableWriter(file, name, varargin)
            t = t@recon.internal.TableDefinition(file, name, varargin{:});
        end

        function addRow(t, values)
            %ADDROW  Adds a row: a cell, a numeric or logical vector, or a struct with a field
            %   per signal. A refused row leaves nothing in the file.
            checkWriting(t.File);
            if (isnumeric(values) || islogical(values)) && isreal(values) && isvector(values) ...
                    && numel(values) == numel(t.Signals)
                addRows(t, reshape(values, 1, []));   % encoded at once
                return
            end
            if iscell(values) && numel(values) == numel(t.Signals) && ~isempty(values) ...
                    && all(cellfun('prodofsize', values) == 1) ...
                    && (all(cellfun('isclass', values, 'double')) ...
                    || all(cellfun('isclass', values, 'logical')))
                addRows(t, reshape([values{:}], 1, []));   % plain numbers: encoded at once
                return
            end
            if isstruct(values)
                values = byName(t, values);
            elseif ~iscell(values)
                values = num2cell(values);
            end
            n = numel(t.Signals);
            if numel(values) ~= n
                error('recon:writer:row', 'A row of %s needs %d values, not %d (5.1.2)', ...
                    t.Name, n, numel(values));
            end
            for k = 1:n
                values{k} = prepare(t, k, values{k});
            end
            body = [uint8(129), recon.msgpack.encode(t.Name), ...
                recon.msgpack.encode(reshape(values, 1, []))];
            entries(t.File, [be32(numel(body)), body]);
        end

        function addRows(t, values)
            %ADDROWS  Adds a row for each row of VALUES: a numeric or logical matrix with a
            %   column per signal (encoded without a loop over rows), or a cell array.
            checkWriting(t.File);
            n = numel(t.Signals);
            if size(values, 2) ~= n
                error('recon:writer:row', 'Rows of %s need %d columns, not %d (5.1.2)', ...
                    t.Name, n, size(values, 2));
            end
            if iscell(values)
                for r = 1:size(values, 1)
                    addRow(t, values(r, :));
                end
                return
            end
            if ~(isnumeric(values) || islogical(values)) || ~isreal(values)
                error('recon:writer:row', 'Rows must be numbers, booleans or a cell array');
            end
            rows = size(values, 1);
            if rows == 0
                return
            end
            head = [uint8(129), recon.msgpack.encode(t.Name), ...
                recon.internal.msgpack_header('array', n)];
            if n > 0 && (all(t.Float32) || ~any(t.Float32) || ~isfloat(values))
                % Every column in one format: the whole matrix at once
                body = [head(ones(rows, 1), :), cells(prepare(t, 1, values))];
            else
                % Each column as a block of bytes, one row of bytes per row
                columns = cell(1, n);
                for k = 1:n
                    columns{k} = cells(prepare(t, k, values(:, k)));
                end
                body = [head(ones(rows, 1), :), columns{:}];
            end
            len = be32(size(body, 2));
            lens = len(ones(rows, 1), :);
            framed = [lens, body]';
            entries(t.File, reshape(framed, 1, []));
        end
    end

    methods (Access = private)
        function values = byName(t, s)
            names = fieldnames(s);
            extra = setdiff(names, t.Signals);
            if ~isempty(extra)
                error('recon:writer:row', '"%s" is not a signal of %s', extra{1}, t.Name);
            end
            values = cell(1, numel(t.Signals));
            for k = 1:numel(t.Signals)
                if ~isfield(s, t.Signals{k})
                    error('recon:writer:row', 'A row of %s has no value for %s', t.Name, ...
                        t.Signals{k});
                end
                values{k} = s.(t.Signals{k});
            end
        end
    end
end

function b = cells(v)
% The msgpack of each element of the matrix V (rows by columns): one row of bytes per row of V,
% each element as a marker and its big-endian payload (all elements the same width)
[rows, cols] = size(v);
if islogical(v)
    b = uint8(194 + v);
    return
elseif isa(v, 'double')
    marker = 203;
elseif isa(v, 'single')
    marker = 202;
elseif strncmp(class(v), 'uint', 4)
    marker = 207;
    v = uint64(v);
else
    marker = 211;
    v = int64(v);
end
x = reshape(v.', 1, []);                       % row by row
w = numel(typecast(x(1), 'uint8'));
payload = reshape(typecast(swapbytes(x), 'uint8'), w, []);
b = [zeros(1, rows * cols, 'uint8') + uint8(marker); payload];   % (repmat is slow in Octave)
b = reshape(b, (w + 1) * cols, rows).';
end

function b = be32(n)
b = uint8(mod(floor(n ./ 2 .^ [24 16 8 0]), 256));
end

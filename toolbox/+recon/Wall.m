classdef Wall < handle
    %WALL  A wall file read into memory (made by recon.openWall).
    %
    %   Wall properties:
    %     Format      - 'wall'
    %     Metadata    - the file metadata (fmeta), a recon.msgpack.Map
    %     TableNames  - 1xN cell of table names, in header order
    %     ObjectNames - 1xN cell of object names, in header order
    %     Truncated   - true if the file ends in an incomplete entry, or reading stopped at an
    %                   entry that could not be decoded (section 9)
    %     Corrupt     - true if reading stopped at an entry that could not be decoded (9.2)
    %
    %   Wall methods:
    %     table   - a table by name (recon.WallTable)
    %     object  - an object by name (recon.WallObject)
    %     tableOf - the table holding a variable, or [] if none does
    %     refresh - reads entries written since; returns the number of new rows
    %
    %   See also recon.openWall, recon.WallTable, recon.WallObject.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Format = 'wall'
        Metadata
        TableNames = cell(1, 0)
        ObjectNames = cell(1, 0)
        Truncated = false
        Corrupt = false
    end

    properties (SetAccess = private, Hidden)
        Source
        Position = 0
        Tables = cell(1, 0)
        Objects = cell(1, 0)
    end

    methods
        function w = Wall(source)
            w.Source = source;
            [header, w.Position, first] = recon.internal.read_header(source, 'recon:wall:v01');
            w.Metadata = recon.internal.metadata_of(header.get('fmeta', []));
            tabs = recon.internal.as_map(header.get('tabs', []));
            w.TableNames = tabs.Keys;
            w.Tables = cell(1, count(tabs));
            for k = 1:count(tabs)
                w.Tables{k} = recon.WallTable(tabs.Keys{k}, tabs.Values{k});
            end
            objs = recon.internal.as_map(header.get('objs', []));
            w.ObjectNames = objs.Keys;
            w.Objects = cell(1, count(objs));
            for k = 1:count(objs)
                w.Objects{k} = recon.WallObject(objs.Keys{k}, objs.Values{k});
            end
            if numel(first) < 65536
                % The first read held the whole file
                read(w, first(w.Position + 1:end));
            else
                refresh(w);
            end
        end

        function t = table(w, name)
            %TABLE  A table by name.
            k = find(strcmp(char(name), w.TableNames), 1);
            if isempty(k)
                error('recon:name:unknown', 'The file has no table "%s"', char(name));
            end
            t = w.Tables{k};
        end

        function o = object(w, name)
            %OBJECT  An object by name.
            k = find(strcmp(char(name), w.ObjectNames), 1);
            if isempty(k)
                error('recon:name:unknown', 'The file has no object "%s"', char(name));
            end
            o = w.Objects{k};
        end

        function t = tableOf(w, variable)
            %TABLEOF  The table holding VARIABLE, or [] if none does.
            t = [];
            for k = 1:numel(w.Tables)
                if has(w.Tables{k}, variable)
                    t = w.Tables{k};
                    return
                end
            end
        end

        function added = refresh(w)
            %REFRESH  Reads the entries written since the file was last read.
            %   ADDED = refresh(W) returns the number of rows added, over all tables. A wall
            %   that stopped at an entry it could not decode (Corrupt) is not read further.
            added = 0;
            if w.Corrupt
                return
            end
            bytes = reshape(w.Source.read(w.Position, Inf), 1, []);
            added = read(w, bytes);
        end

        function disp(w)
            fprintf('  recon.Wall: %d tables, %d objects%s\n', numel(w.TableNames), ...
                numel(w.ObjectNames), ifelse(w.Truncated, ' (truncated)', ''));
            for k = 1:numel(w.Tables)
                fprintf('    %s: %d variables, %d rows\n', w.TableNames{k}, ...
                    numel(w.Tables{k}.Variables), w.Tables{k}.RowCount);
            end
        end
    end

    methods (Access = private)
        function added = read(w, bytes)
            names = w.TableNames;
            nsigs = cellfun(@(t) numel(t.Signals), w.Tables);
            [rows, fields, consumed, truncated, corrupt] = recon.internal.parse_wall(bytes, ...
                names, nsigs, w.ObjectNames);
            w.Position = w.Position + consumed;
            added = 0;
            for k = 1:numel(w.Tables)
                added = added + append(w.Tables{k}, rows{k});
            end
            for k = 1:numel(w.Objects)
                append(w.Objects{k}, fields{k}{1}, fields{k}{2});
            end
            w.Truncated = truncated;
            if corrupt
                w.Corrupt = true;
                warning('recon:wall:corrupt', ['An entry of the wall could not be decoded; ' ...
                    'it was read up to the entry before (CLARIFICATIONS.md 9.2)']);
            elseif truncated
                warning('recon:wall:truncated', ['The wall ends in an incomplete entry; ' ...
                    'it was read up to the last complete one (CLARIFICATIONS.md 9.1)']);
            end
        end
    end
end

function out = ifelse(c, a, b)
if c
    out = a;
else
    out = b;
end
end

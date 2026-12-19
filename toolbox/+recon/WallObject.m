classdef WallObject < handle
    %WALLOBJECT  One object of a wall file (from recon.Wall's object method).
    %
    %   WallObject properties:
    %     Name     - the object's name
    %     Metadata - the object metadata (its objs entry), a recon.msgpack.Map
    %
    %   WallObject methods:
    %     fields - the object's value: its field entries applied in file order (5.1.5)
    %
    %   See also recon.Wall.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Name
        Metadata
    end

    properties (Access = private)
        Keys = cell(1, 0)
        Values = cell(1, 0)
    end

    methods
        function o = WallObject(name, metadata)
            o.Name = name;
            o.Metadata = recon.internal.metadata_of(metadata);
        end

        function m = fields(o)
            %FIELDS  The object's value, a recon.msgpack.Map. A later value for a field replaces
            %   an earlier one; nested maps are replaced, not merged (5.1.5).
            m = recon.msgpack.Map(o.Keys, o.Values);
        end
    end

    methods (Hidden)
        function append(o, keys, values)
            o.Keys = [o.Keys, keys];
            o.Values = [o.Values, values];
        end
    end
end

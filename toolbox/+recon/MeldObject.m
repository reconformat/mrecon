classdef MeldObject < handle
    %MELDOBJECT  One object of a meld file (from recon.MeldReader's object method).
    %
    %   MeldObject properties:
    %     Name     - the object's name
    %     Metadata - the object metadata (ometa), a recon.msgpack.Map
    %
    %   MeldObject methods:
    %     isAvailable - whether the object's data was written (6.4)
    %     fields      - the object's value, a recon.msgpack.Map (5.4)
    %
    %   See also recon.MeldReader.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Name
        Metadata
    end

    properties (Access = private)
        Reader
        Block
    end

    methods
        function o = MeldObject(reader, name, spec)
            o.Reader = reader;
            o.Name = name;
            spec = recon.internal.as_map(spec);
            o.Metadata = recon.internal.metadata_of(spec.get('ometa', []));
            o.Block = recon.internal.locate(spec);
        end

        function tf = isAvailable(o)
            %ISAVAILABLE  Whether the header locates the object's data (6.4).
            tf = ~isempty(o.Block);
        end

        function value = fields(o)
            %FIELDS  The object's value: a map from field names to values (5.4).
            if isempty(o.Block)
                error('recon:data:missing', 'The data of object "%s" was never written (6.4)', ...
                    o.Name);
            end
            value = readValue(o.Reader, o.Block);
        end
    end
end

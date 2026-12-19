classdef WallObjectWriter < handle
    %WALLOBJECTWRITER  An object of a wall being written (from recon.WallWriter's addObject).
    %
    %   WallObjectWriter methods:
    %     addFields - sets fields: each replaces any earlier value of that field (5.1.5)
    %
    %   See also recon.WallWriter.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Name
    end

    properties (SetAccess = private, Hidden)
        File
        Metadata
    end

    methods
        function o = WallObjectWriter(file, name, varargin)
            o.File = file;
            o.Name = name;
            opts = recon.internal.writer_options(varargin, {'Metadata'});
            o.Metadata = recon.internal.check_metadata(opts.Metadata, ['object ' name]);
        end

        function addFields(o, fields)
            %ADDFIELDS  Writes FIELDS (a struct, recon.msgpack.Map or containers.Map) as one
            %   field entry.
            checkWriting(o.File);
            if ~(isa(fields, 'recon.msgpack.Map') || (isstruct(fields) && isscalar(fields)) ...
                    || isa(fields, 'containers.Map'))
                error('recon:writer:fields', 'Fields are a struct or a map');
            end
            body = [uint8(129), recon.msgpack.encode(o.Name), recon.msgpack.encode(fields)];
            entries(o.File, [be32(numel(body)), body]);
        end
    end
end

function b = be32(n)
b = uint8(mod(floor(n ./ 2 .^ [24 16 8 0]), 256));
end

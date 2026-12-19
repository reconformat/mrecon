classdef MeldObjectWriter < handle
    %MELDOBJECTWRITER  An object of a meld being written (from recon.MeldWriter's addObject).
    %
    %   MeldObjectWriter methods:
    %     write - writes the object's fields, once (5.4)
    %
    %   See also recon.MeldWriter.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Name
    end

    properties (SetAccess = private, Hidden)
        File
        Metadata
        Location = []
    end

    methods
        function o = MeldObjectWriter(file, name, varargin)
            o.File = file;
            o.Name = name;
            opts = recon.internal.writer_options(varargin, {'Metadata'});
            o.Metadata = recon.internal.check_metadata(opts.Metadata, ['object ' name]);
        end

        function write(o, fields)
            %WRITE  Writes the object's fields (a struct, recon.msgpack.Map or containers.Map).
            checkWriting(o.File);
            if ~isempty(o.Location)
                error('recon:writer:written', 'Object %s has been written already', o.Name);
            end
            if ~(isa(fields, 'recon.msgpack.Map') || (isstruct(fields) && isscalar(fields)) ...
                    || isa(fields, 'containers.Map'))
                error('recon:writer:fields', 'Fields are a struct or a map');
            end
            o.Location = block(o.File, recon.msgpack.encode(fields));
        end
    end
end

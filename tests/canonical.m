% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function c = canonical(r, withData)
%CANONICAL  A reader's content in the canonical form of recon-spec's fixtures/README.md.
%   C = canonical(R) builds, from a recon.Wall or recon.MeldReader, the structure the fixtures'
%   expected.json holds, as recon.msgpack.Map objects. canonical(R, false) leaves out values
%   and object fields (for a compressed meld, whose data cannot be read here).
if nargin < 2
    withData = true;
end
tables = cell(1, numel(r.TableNames));
for k = 1:numel(r.TableNames)
    t = r.table(r.TableNames{k});
    names = cell(1, 0);
    vars = cell(1, 0);
    for j = 1:numel(t.Variables)
        v = t.Variables{j};
        if ~t.isAvailable(v)
            continue
        end
        if withData
            entry = map('metadata', t.variableMetadata(v), 'values', t.data(v));
        else
            entry = map('metadata', t.variableMetadata(v));
        end
        names{end + 1} = v; %#ok<AGROW>
        vars{end + 1} = entry; %#ok<AGROW>
    end
    tables{k} = map('metadata', t.Metadata, 'variables', recon.msgpack.Map(names, vars));
end
objects = cell(1, numel(r.ObjectNames));
for k = 1:numel(r.ObjectNames)
    o = r.object(r.ObjectNames{k});
    if withData
        objects{k} = map('metadata', o.Metadata, 'fields', o.fields());
    else
        objects{k} = map('metadata', o.Metadata);
    end
end
c = map('format', r.Format, 'metadata', r.Metadata, ...
    'tables', recon.msgpack.Map(r.TableNames, tables), ...
    'objects', recon.msgpack.Map(r.ObjectNames, objects));
end

function m = map(varargin)
m = recon.msgpack.Map(varargin(1:2:end), varargin(2:2:end));
end

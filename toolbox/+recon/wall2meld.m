function wall2meld(wall, path, varargin)
%WALL2MELD  Converts a wall to a meld.
%   recon.wall2meld(WALL, PATH) writes the wall WALL (a recon.Wall, or anything recon.openWall
%   reads) to a meld at PATH: the same tables, signals, aliases (stored once, untransformed,
%   with their transform: 5.3.3), objects (their fields applied, 5.1.5) and metadata. Signals
%   keep their stored types: integers stay integers and float 32 stays float 32. An alias whose
%   signal is missing (5.2.1) or whose transform is invalid is left out, with a
%   recon:wall2meld:alias warning.
%
%   recon.wall2meld(WALL, PATH, 'Compress', true) writes a gzip meld, with the shuffle filter
%   on float columns unless 'Shuffle', false (see recon.MeldWriter).
%
%   See also recon.openWall, recon.MeldWriter.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if ~isa(wall, 'recon.Wall')
    wall = recon.openWall(wall);
end
opts = recon.internal.writer_options(varargin, {'Compress', 'Shuffle'});
m = recon.MeldWriter(path, 'Metadata', given(wall.Metadata), 'Compress', opts.Compress, ...
    'Shuffle', opts.Shuffle);
tables = cell(1, numel(wall.TableNames));
raws = cell(1, numel(wall.TableNames));
for k = 1:numel(wall.TableNames)
    src = wall.table(wall.TableNames{k});
    t = m.addTable(src.Name, 'Metadata', given(src.Metadata));
    raws{k} = cell(1, numel(src.Signals));
    for j = 1:numel(src.Signals)
        s = src.Signals{j};
        raws{k}{j} = raw(src, s);
        t.addSignal(s, 'Metadata', given(src.variableMetadata(s)), ...
            'Float32', isa(raws{k}{j}, 'single'));
    end
    for j = 1:numel(src.Aliases)
        a = src.Aliases{j};
        if ~src.isAvailable(a)
            warning('recon:wall2meld:alias', ...
                '%s.%s is left out: it is not an alias of a signal (5.2.1)', src.Name, a);
            continue
        end
        try
            t.addAlias(a, src.aliasOf(a), 'Transform', src.transform(a), ...
                'Metadata', given(src.variableMetadata(a)));
        catch e
            if ~strcmp(e.identifier, 'recon:transform:invalid')
                rethrow(e);
            end
            warning('recon:wall2meld:alias', '%s.%s is left out: %s', src.Name, a, e.message);
        end
    end
    tables{k} = t;
end
objects = cell(1, numel(wall.ObjectNames));
for k = 1:numel(wall.ObjectNames)
    o = wall.object(wall.ObjectNames{k});
    objects{k} = m.addObject(o.Name, 'Metadata', given(o.Metadata));
end
m.finalize();
for k = 1:numel(tables)
    signals = tables{k}.Signals;
    for j = 1:numel(signals)
        tables{k}.write(signals{j}, raws{k}{j});
    end
end
for k = 1:numel(objects)
    o = wall.object(wall.ObjectNames{k});
    objects{k}.write(o.fields());
end
m.close();
end

function m = given(m)
% Metadata worth writing: none for an empty map
if isa(m, 'recon.msgpack.Map') && count(m) == 0
    m = [];
end
end

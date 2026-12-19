classdef Map < handle
    %MAP  A msgpack map: keys and values, in the order they were written.
    %   M = recon.msgpack.Map(KEYS, VALUES) makes a map from two cell arrays of the same length.
    %   Keys are usually character vectors, but a msgpack map may have keys of any type. A key
    %   given more than once keeps its first position and its last value, as a Python dict does
    %   (pyrecon is recon's reference reader).
    %
    %   Maps are what recon.msgpack.unpack returns for msgpack maps, and recon.msgpack.encode
    %   writes them back in the same order. A map does not change once made.
    %
    %   Map properties:
    %     Keys   - 1xN cell of keys
    %     Values - 1xN cell of values
    %
    %   Map methods:
    %     count  - the number of entries
    %     isKey  - whether a key is present
    %     get    - the value for a key, or a default
    %
    %   See also recon.msgpack.unpack, recon.msgpack.encode.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        Keys = cell(1, 0)
        Values = cell(1, 0)
    end

    properties (Access = private)
        % containers.Map from each non-empty character key to its position, made on the first
        % lookup in a large map
        Index = []
    end

    methods
        function m = Map(keys, values)
            if nargin == 0
                return
            end
            if ~iscell(keys) || ~iscell(values) || numel(keys) ~= numel(values)
                error('recon:msgpack:mapArguments', ...
                    'A map needs two cell arrays of the same length: keys and values');
            end
            keys = reshape(keys, 1, []);
            values = reshape(values, 1, []);
            [keys, values] = dedupe(keys, values);
            m.Keys = keys;
            m.Values = values;
        end

        function n = count(m)
            %COUNT  The number of entries.
            n = numel(m.Keys);
        end

        function tf = isKey(m, key)
            %ISKEY  Whether KEY is one of the map's keys.
            tf = position(m, key) > 0;
        end

        function v = get(m, key, default)
            %GET  The value for KEY.
            %   V = get(M, KEY) returns the value, or raises recon:msgpack:noKey if KEY is absent.
            %   V = get(M, KEY, DEFAULT) returns DEFAULT if KEY is absent.
            k = position(m, key);
            if k > 0
                v = m.Values{k};
            elseif nargin > 2
                v = default;
            else
                if ischar(key)
                    error('recon:msgpack:noKey', 'The map has no key "%s"', key);
                end
                error('recon:msgpack:noKey', 'The map has no such key');
            end
        end

        function disp(m)
            fprintf('  recon.msgpack.Map with %d entries\n', numel(m.Keys));
            shown = min(numel(m.Keys), 10);
            for k = 1:shown
                if ischar(m.Keys{k})
                    name = ['"' m.Keys{k} '"'];
                else
                    name = sprintf('<%s>', class(m.Keys{k}));
                end
                v = m.Values{k};
                fprintf('    %s: %s\n', name, summary(v));
            end
            if shown < numel(m.Keys)
                fprintf('    ...\n');
            end
        end
    end

    methods (Access = private)
        function k = position(m, key)
            if isa(key, 'string') && isscalar(key)
                key = char(key);
            end
            if ~ischar(key)
                k = 0;
                for j = 1:numel(m.Keys)
                    if ~ischar(m.Keys{j}) && isequal(class(m.Keys{j}), class(key)) ...
                            && isequal(m.Keys{j}, key)
                        k = j;
                        return
                    end
                end
                return
            end
            if numel(m.Keys) <= 20000 || isempty(key)
                k = find(strcmp(key, m.Keys), 1);
                if isempty(k)
                    k = 0;
                end
                return
            end
            if isempty(m.Index)
                chars = cellfun('isclass', m.Keys, 'char') & ~cellfun('isempty', m.Keys);
                where = find(chars);
                if isempty(where)
                    m.Index = containers.Map('KeyType', 'char', 'ValueType', 'double');
                else
                    m.Index = containers.Map(m.Keys(where), num2cell(where));
                end
            end
            if isKey(m.Index, key)
                k = m.Index(key);
            else
                k = 0;
            end
        end
    end
end

function [keys, values] = dedupe(keys, values)
% A repeated key keeps its first position and its last value
n = numel(keys);
if n < 2
    return
end
chars = cellfun('isclass', keys, 'char');
drop = false(1, n);
if all(chars) && n <= 16
    % Small maps (most of a header): compare each key with the ones before it
    repeated = false;
    for k = 2:n
        if any(strcmp(keys{k}, keys(1:k - 1)))
            repeated = true;
            break
        end
    end
    if ~repeated
        return
    end
end
if any(chars)
    where = find(chars);
    [u, ~, j] = unique(keys(where));
    if numel(u) < numel(where)
        for g = 1:numel(u)
            same = where(j == g);
            if numel(same) > 1
                values{same(1)} = values{same(end)};
                drop(same(2:end)) = true;
            end
        end
    end
end
others = find(~chars);
for a = 1:numel(others)
    if drop(others(a))
        continue
    end
    for b = a + 1:numel(others)
        i = others(a);
        j = others(b);
        if ~drop(j) && strcmp(class(keys{i}), class(keys{j})) && isequal(keys{i}, keys{j})
            values{i} = values{j};
            drop(j) = true;
        end
    end
end
if any(drop)
    keys = keys(~drop);
    values = values(~drop);
end
end

function s = summary(v)
if ischar(v) && size(v, 1) <= 1
    if numel(v) > 40
        s = ['"' v(1:37) '..."'];
    else
        s = ['"' v '"'];
    end
elseif (isnumeric(v) || islogical(v)) && isscalar(v)
    s = sprintf('%s %s', class(v), num2str(v));
elseif isa(v, 'recon.msgpack.Map')
    s = sprintf('map of %d', count(v));
else
    s = sprintf('%s %s', strjoin(arrayfun(@num2str, size(v), 'UniformOutput', false), 'x'), class(v));
end
end

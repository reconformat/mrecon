function [rows, fields, consumed, truncated, corrupt] = parse_wall(b, names, nsigs, onames)
%PARSE_WALL  Decodes complete wall entries (CLARIFICATIONS.md 1.2, 5.1, 9).
%   [ROWS, FIELDS, CONSUMED, TRUNCATED, CORRUPT] = recon.internal.parse_wall(B, NAMES, NSIGS,
%   ONAMES) reads the entries in the uint8 row B, which starts at an entry. NAMES and NSIGS are
%   the tables' names and signal counts, ONAMES the objects' names.
%
%   ROWS{t} is a 1xNSIGS(t) cell of the new values of each signal of table t, each a row (a
%   typed vector or a cell). FIELDS{o} is a 1x2 cell {keys, values} of object o's field
%   entries in file order. CONSUMED is the number of bytes of the entries read. TRUNCATED is
%   true when B ends in an incomplete entry (9.1) or an entry cannot be decoded (9.2), when
%   CORRUPT is also true: reading stops before that entry and no partial row is returned
%   (9.3). Entries for undeclared names are skipped (5.1.4).
%
%   Rows of scalars are decoded without a loop over rows: each table's rows are found at once,
%   the k-th value of every row is located in one vectorised step, and each column is converted
%   at once. Entries of any other shape are decoded one at a time.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

b = reshape(b, 1, []);
n = numel(b);
nt = numel(names);
no = numel(onames);

% Entry boundaries: a 4-byte big-endian length, then that many bytes. The loop is over runs
% of entries of one length, not over entries.
starts = zeros(1, 1024);
lens = zeros(1, 1024);
e = 0;
p = 1;
tail = false;
while p <= n
    if p + 3 > n
        tail = true;
        break
    end
    len = ((double(b(p)) * 256 + double(b(p + 1))) * 256 + double(b(p + 2))) * 256 ...
        + double(b(p + 3));
    if p + 3 + len > n
        tail = true;
        break
    end
    % A run of entries of the same length (a table's rows usually are) is checked at once
    stride = 4 + len;
    run = 1;
    fit = floor((n - p + 1) / stride);   % entries of this length that fit in what is left
    if fit > 1
        probe = min(fit, 8);
        same = lengths_at(b, p + stride * (1:probe - 1)) == len;
        if all(same) && fit > probe
            same = lengths_at(b, p + stride * (1:fit - 1)) == len;
        end
        miss = find(~same, 1);
        if isempty(miss)
            run = 1 + numel(same);
        else
            run = miss;
        end
    end
    if e + run > numel(starts)
        starts(2 * (e + run)) = 0;
        lens(2 * (e + run)) = 0;
    end
    starts(e + 1:e + run) = p + 4 + stride * (0:run - 1);
    lens(e + 1:e + run) = len;
    e = e + run;
    p = p + stride * run;
end
S = starts(1:e);
L = lens(1:e);
E = S + L - 1;
bad = Inf;

% Entries of the usual shape: a one-key map (0x81) whose key is a str
at = @(q) double(b(min(max(q, 1), n)));
fast = L >= 3 & at(S) == 129;
K = S + 1;
km = at(K);
klen = zeros(1, e);
kstart = K + 1;
fix = fast & km >= 160 & km <= 191;
klen(fix) = km(fix) - 160;
w = zeros(1, e);
w(km == 217) = 1;
w(km == 218) = 2;
w(km == 219) = 4;
long = fast & w > 0 & K + w < E;
for j = 1:4
    use = long & w >= j;
    klen(use) = klen(use) * 256 + at(K(use) + j);
end
kstart(long) = K(long) + 1 + w(long);
strkey = (fix | long) & kstart + klen - 1 < E;
V = kstart + klen;   % where the value starts

owner = zeros(1, e);   % t > 0: table t; -o: object o; 0: decoded one at a time
allnames = [names, onames];
ids = [1:nt, -(1:no)];
for k = 1:numel(allnames)
    nb = name_bytes(allnames{k});
    cand = find(strkey & owner == 0 & klen == numel(nb));
    if isempty(cand)
        continue
    end
    if ~isempty(nb)
        idx = bsxfun(@plus, kstart(cand)', 0:numel(nb) - 1);
        same = all(bsxfun(@eq, reshape(b(idx), size(idx)), nb), 2)';
        cand = cand(same);
    end
    owner(cand) = ids(k);
end

% Entries of any other shape (or for undeclared names, checked here as 9.2 allows)
slowRows = repmat({cell(0, 2)}, 1, nt);    % {entry index, values}
slowFields = repmat({cell(0, 2)}, 1, no);  % {entry index, map}
for i = reshape(find(owner == 0), 1, [])
    try
        value = recon.msgpack.decode(b(S(i):E(i)));
    catch
        bad = i;
        break
    end
    if ~isa(value, 'recon.msgpack.Map')
        bad = i;
        break
    end
    for k = 1:count(value)
        key = value.Keys{k};
        if ~ischar(key)
            continue
        end
        t = find(strcmp(key, names), 1);
        o = find(strcmp(key, onames), 1);
        if ~isempty(t)
            row = value.Values{k};
            if ~iscell(row) || numel(row) ~= nsigs(t)
                bad = min(bad, i);
                break
            end
            slowRows{t}(end + 1, :) = {i, row};
        elseif ~isempty(o)
            if ~isa(value.Values{k}, 'recon.msgpack.Map')
                bad = min(bad, i);
                break
            end
            slowFields{o}(end + 1, :) = {i, value.Values{k}};
        end
    end
    if bad <= i
        break
    end
end

% Rows: locate the k-th value of every row at once
fastRows = cell(1, nt);
positions = cell(1, nt);
for t = 1:nt
    r = find(owner == t & (1:e) < bad);
    if isempty(r)
        fastRows{t} = zeros(1, 0);
        positions{t} = zeros(nsigs(t), 0);
        continue
    end
    v = V(r);
    last = E(r);
    h = at(v);
    cnt = -ones(1, numel(r));
    first = v + 1;
    fa = h >= 144 & h <= 159;
    cnt(fa) = h(fa) - 144;
    a16 = h == 220 & v + 2 <= last;
    cnt(a16) = at(v(a16) + 1) * 256 + at(v(a16) + 2);
    first(a16) = v(a16) + 3;
    a32 = h == 221 & v + 4 <= last;
    cnt(a32) = ((at(v(a32) + 1) * 256 + at(v(a32) + 2)) * 256 + at(v(a32) + 3)) * 256 ...
        + at(v(a32) + 4);
    first(a32) = v(a32) + 5;
    ok = cnt == nsigs(t);
    nested = false(1, numel(r));
    P = zeros(nsigs(t), numel(r));
    cur = first;
    for k = 1:nsigs(t)
        ok = ok & cur <= last;
        P(k, :) = cur;
        sz = zeros(1, numel(r));
        live = ok & ~nested;
        sz(live) = recon.internal.scalar_sizes(b, cur(live));
        nested = nested | (live & sz == 0);
        cur = cur + sz;
    end
    ok = ok & (nested | cur - 1 == last);
    if any(~ok)
        bad = min(bad, r(find(~ok, 1)));
    end
    % Rows holding arrays or maps: one at a time
    for j = reshape(find(ok & nested), 1, [])
        if r(j) >= bad
            break
        end
        try
            [row, next] = recon.msgpack.unpack(b, v(j));
        catch
            row = [];
            next = 0;
        end
        if ~iscell(row) || numel(row) ~= nsigs(t) || next ~= last(j) + 1
            bad = min(bad, r(j));
            break
        end
        slowRows{t}(end + 1, :) = {r(j), row};
    end
    keep = ok & ~nested;
    fastRows{t} = r(keep);
    positions{t} = P(:, keep);
end

% Field entries
fastFields = cell(1, no);
for o = 1:no
    fastFields{o} = cell(0, 2);
    for i = reshape(find(owner == -o), 1, [])
        if i >= bad
            break
        end
        try
            [value, next] = recon.msgpack.unpack(b, V(i));
        catch
            value = [];
            next = 0;
        end
        if ~isa(value, 'recon.msgpack.Map') || next ~= E(i) + 1
            bad = min(bad, i);
            break
        end
        fastFields{o}(end + 1, :) = {i, value};
    end
end

% Everything before the first bad entry
rows = cell(1, nt);
for t = 1:nt
    keep = fastRows{t} < bad;
    rows{t} = assemble(b, fastRows{t}(keep), positions{t}(:, keep), below(slowRows{t}, bad), ...
        nsigs(t));
end
fields = cell(1, no);
for o = 1:no
    found = [fastFields{o}; below(slowFields{o}, bad)];
    keys = cell(1, 0);
    values = cell(1, 0);
    if ~isempty(found)
        [~, order] = sort([found{:, 1}]);
        for j = order
            m = found{j, 2};
            keys = [keys, m.Keys]; %#ok<AGROW>
            values = [values, m.Values]; %#ok<AGROW>
        end
    end
    fields{o} = {keys, values};
end
corrupt = isfinite(bad);
truncated = tail || corrupt;
if corrupt
    consumed = S(bad) - 5;
elseif e > 0
    consumed = E(e);
else
    consumed = 0;
end
end

function len = lengths_at(b, q)
% The 4-byte big-endian lengths starting at each of the positions Q
len = ((double(b(q)) * 256 + double(b(q + 1))) * 256 + double(b(q + 2))) * 256 ...
    + double(b(q + 3));
end

function out = below(list, bad)
if isempty(list)
    out = cell(0, 2);
else
    out = list([list{:, 1}] < bad, :);
end
end

function cols = assemble(b, entries, P, slow, nsig)
% Each signal's new values: converted at once, with rows decoded one at a time merged in
cols = cell(1, nsig);
for k = 1:nsig
    pos = P(k, :);
    if isempty(pos)
        vals = zeros(1, 0);
    else
        vals = recon.internal.convert_scalars(b, pos, b(pos));
        if iscell(vals)
            vals = cell(1, numel(pos));
            for j = 1:numel(pos)
                vals{j} = recon.msgpack.unpack(b, pos(j));
            end
        end
    end
    cols{k} = vals;
end
if isempty(slow)
    return
end
[~, order] = sort([entries, slow{:, 1}]);
for k = 1:nsig
    vals = cols{k};
    if ~iscell(vals)
        vals = num2cell(vals);
    end
    extra = cellfun(@(row) row{k}, slow(:, 2)', 'UniformOutput', false);
    merged = [vals, extra];
    cols{k} = retype(merged(order));
end
end

function out = retype(c)
% Values decoded one at a time back into a typed row, where convert_scalars would make one
out = c;
if isempty(c) || ~all(cellfun('prodofsize', c) == 1)
    return
end
classes = cellfun(@class, c, 'UniformOutput', false);
numeric = cellfun(@isnumeric, c) & ~strcmp(classes, 'uint8');
if all(strcmp(classes, 'logical'))
    out = [c{:}];
elseif all(numeric)
    if all(strcmp(classes, classes{1}))
        out = [c{:}];
    elseif any(strcmp(classes, 'double') | strcmp(classes, 'single'))
        out = cellfun(@double, c);
    end
end
end

function nb = name_bytes(name)
if isempty(name)
    nb = zeros(1, 0, 'uint8');
else
    nb = reshape(uint8(unicode2native(name, 'UTF-8')), 1, []);
end
end

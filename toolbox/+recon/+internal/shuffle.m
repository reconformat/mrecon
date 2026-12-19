function out = shuffle(bytes, inverse)
%SHUFFLE  The shuffle filter of CLARIFICATIONS.md 7.7, or (INVERSE true) its reverse.
%   OUT = recon.internal.shuffle(BYTES, false) splits a msgpack array of n float 64s (or n
%   float 32s) into its array header and byte planes: the first byte of every record, then the
%   second, and so on. OUT = recon.internal.shuffle(BYTES, true) puts the records back. Both
%   are one reshape and transpose. Raises recon:format:column when BYTES is not such a column.
%   Not public API.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

b = reshape(bytes, 1, []);
if isempty(b)
    bad();
end
first = double(b(1));
if first >= 144 && first <= 159
    n = first - 144;
    head = 1;
elseif first == 220 && numel(b) >= 3
    n = double(b(2:3)) * [256; 1];
    head = 3;
elseif first == 221 && numel(b) >= 5
    n = double(b(2:5)) * [16777216; 65536; 256; 1];
    head = 5;
else
    bad();
end
if n == 0
    out = b(1:head);
    return
end
width = (numel(b) - head) / n;
if width ~= 5 && width ~= 9
    bad();
end
code = 202 + (width == 9);   % CA float 32, CB float 64
if inverse
    planes = reshape(b(head + 1:end), n, width);
    if any(planes(:, 1) ~= code)
        bad();
    end
    out = [b(1:head), reshape(planes.', 1, [])];
else
    records = reshape(b(head + 1:end), width, n);
    if any(records(1, :) ~= code)
        bad();
    end
    out = [b(1:head), reshape(records.', 1, [])];
end
end

function bad()
error('recon:format:column', ...
    'A shuffled block is not a column of floats of one width (7.7)');
end

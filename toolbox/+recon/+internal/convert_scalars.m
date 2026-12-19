function values = convert_scalars(b, starts, m)
%CONVERT_SCALARS  Converts msgpack scalars at known positions into one typed row vector.
%   VALUES = recon.internal.convert_scalars(B, STARTS, M) converts the scalars starting at
%   B(STARTS), whose first bytes are M = B(STARTS), as recon.msgpack.unpack_column describes
%   (single, double, int64, uint64 or logical), each msgpack format at once. It returns {}
%   if they do not form one typed vector; the caller then decodes one value at a time.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

len = numel(starts);
isbool = m == 194 | m == 195;
% nil, str and bin (and anything that is not a fixed-width scalar) make no typed vector
if any(m == 192) || any(m >= 160 & m <= 191) || any(m >= 196 & m <= 198) ...
        || any(m >= 217 & m <= 223) || any(m >= 128 & m <= 159) || any(m >= 199 & m <= 201) ...
        || any(m >= 212 & m <= 216) || any(m == 193)
    values = {};
    return
end
if any(isbool)
    if all(isbool)
        values = m == 195;
    else
        values = {};
    end
    return
end
isfloat = m == 202 | m == 203;
if all(m == 202)
    values = payload(b, starts, 5, 'single');
    return
end
if any(isfloat)
    values = zeros(1, len);
else
    values = zeros(1, len, 'int64');
end
big = [];
for f = unique(m)
    idx = m == f;
    switch double(f)
        case 202
            v = double(payload(b, starts(idx), 5, 'single'));
        case 203
            v = payload(b, starts(idx), 9, 'double');
        case 204
            v = int64(b(starts(idx) + 1));
        case 205
            v = int64(payload(b, starts(idx), 3, 'uint16'));
        case 206
            v = int64(payload(b, starts(idx), 5, 'uint32'));
        case 207
            u = payload(b, starts(idx), 9, 'uint64');
            if any(bitshift(u, -63) ~= 0)
                big = idx;
                bigvalues = u;
                continue
            end
            v = int64(u);
        case 208
            v = int64(payload(b, starts(idx), 2, 'int8'));
        case 209
            v = int64(payload(b, starts(idx), 3, 'int16'));
        case 210
            v = int64(payload(b, starts(idx), 5, 'int32'));
        case 211
            v = payload(b, starts(idx), 9, 'int64');
        otherwise
            % fixints: 0-127 and 224-255 (-32 to -1)
            x = double(f);
            v = int64(x - 256 * (x >= 224));
    end
    if isa(values, 'double')
        values(idx) = double(v);
    else
        values(idx) = v;
    end
end
if ~isempty(big)
    if isa(values, 'double')
        values(big) = double(bigvalues);
    elseif any(values(~big) < 0)
        values = {};
    else
        u = uint64(values);
        u(big) = bigvalues;
        values = u;
    end
end
end

function v = payload(b, starts, size, cls)
% The big-endian payloads after the first byte of each element, converted at once
k = size - 1;
if k == 1
    v = typecast(b(starts + 1), cls);
    return
end
idx = bsxfun(@plus, starts(:), 1:k)';
v = swapbytes(typecast(reshape(b(idx), 1, []), cls));
end

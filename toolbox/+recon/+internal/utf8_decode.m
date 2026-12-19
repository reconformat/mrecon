function s = utf8_decode(bytes)
%UTF8_DECODE  Decodes UTF-8 bytes into a character vector, replacing what is not UTF-8.
%   S = recon.internal.utf8_decode(BYTES) decodes the uint8 row vector BYTES. Each maximal part
%   of the bytes that is not valid UTF-8 becomes one U+FFFD, as Python's "replace" error handler
%   and the WHATWG decoder do (CLARIFICATIONS.md 2.1.4: a reader should not fail on such strings).
%
%   MATLAB characters are UTF-16 code units; Octave characters are the UTF-8 bytes themselves.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

bytes = reshape(uint8(bytes), 1, []);
if all(bytes < 128)
    s = char(bytes);
    return
end
valid = repair(bytes);
if recon.internal.is_octave()
    s = char(valid);
else
    s = native2unicode(valid, 'UTF-8');
end
end

function out = repair(b)
% Returns B with each maximal invalid subpart replaced by EF BF BD
n = numel(b);
out = zeros(1, 3 * n, 'uint8');
o = 0;
i = 1;
while i <= n
    c = b(i);
    if c < 128
        o = o + 1;
        out(o) = c;
        i = i + 1;
        continue
    end
    % The sequence length and the range allowed for the second byte (Unicode table 3-7)
    lo = 128;
    hi = 191;
    if c >= 194 && c <= 223
        len = 2;
    elseif c == 224
        len = 3;
        lo = 160;
    elseif (c >= 225 && c <= 236) || c == 238 || c == 239
        len = 3;
    elseif c == 237
        len = 3;
        hi = 159;
    elseif c == 240
        len = 4;
        lo = 144;
    elseif c >= 241 && c <= 243
        len = 4;
    elseif c == 244
        len = 4;
        hi = 143;
    else
        len = 0;
    end
    good = 1;
    if len > 0
        while good < len && i + good <= n
            d = b(i + good);
            if good == 1
                ok = d >= lo && d <= hi;
            else
                ok = d >= 128 && d <= 191;
            end
            if ~ok
                break
            end
            good = good + 1;
        end
    end
    if len > 0 && good == len
        out(o + 1:o + len) = b(i:i + len - 1);
        o = o + len;
    else
        out(o + 1:o + 3) = uint8([239 191 189]);
        o = o + 3;
    end
    i = i + good;
end
out = out(1:o);
end

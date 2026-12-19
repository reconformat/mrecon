% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function b = hex(text)
%HEX  Bytes from hexadecimal text: hex('92 c3 c0') is uint8([146 195 192]). Spaces are ignored.
text = text(~isspace(text));
b = uint8(hex2dec(reshape(text, 2, [])'))';
end

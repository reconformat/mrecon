function value = decode(bytes)
%DECODE  Decodes msgpack data that holds exactly one value.
%   VALUE = recon.msgpack.decode(BYTES) decodes the uint8 vector BYTES, which must be one
%   complete msgpack value and nothing more (recon:msgpack:trailing otherwise). Values become
%   MATLAB values as recon.msgpack.unpack describes.
%
%   See also recon.msgpack.unpack, recon.msgpack.encode.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

[value, next] = recon.msgpack.unpack(bytes, 1);
if next <= numel(bytes)
    error('recon:msgpack:trailing', '%d bytes follow the msgpack value', numel(bytes) - next + 1);
end
end

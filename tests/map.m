% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function m = map(varargin)
%MAP  A recon.msgpack.Map from alternating keys and values, for tests: map('a', 1, 'b', 2).
m = recon.msgpack.Map(varargin(1:2:end), varargin(2:2:end));
end

function [header, dataStart, first] = read_header(source, ident)
%READ_HEADER  Reads and decodes a recon file's header (CLARIFICATIONS.md 1.1).
%   [HEADER, DATASTART, FIRST] = recon.internal.read_header(SOURCE, IDENT) checks the 14-byte
%   identifier IDENT ('recon:wall:v01' or 'recon:meld:v01'), reads the header length and
%   decodes the header, in one read of 64 KiB when the header fits (a second read otherwise).
%   HEADER is a recon.msgpack.Map; DATASTART is the 0-based offset of the byte after it; FIRST
%   holds the bytes read from offset 0.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

first = reshape(source.read(0, 65536), 1, []);
if numel(first) < 14 || ~isequal(char(first(1:14)), ident)
    found = char(first(1:min(14, end)));
    found(found < 32 | found > 126) = '?';
    error('recon:format:identifier', 'Not a %s file: it starts "%s" (1.1.4)', ident, found);
end
if numel(first) < 18
    error('recon:format:truncated', 'The file ends inside its header length');
end
len = double(first(15)) * 16777216 + double(first(16)) * 65536 + double(first(17)) * 256 ...
    + double(first(18));
dataStart = 18 + len;
if dataStart <= numel(first)
    bytes = first(19:dataStart);
else
    rest = reshape(source.read(numel(first), dataStart - numel(first)), 1, []);
    if numel(first) + numel(rest) < dataStart
        error('recon:format:truncated', 'The header runs past the end of the file');
    end
    bytes = [first(19:end), rest];
end
try
    header = recon.msgpack.decode(bytes);
catch e
    error('recon:format:header', 'The header is not valid msgpack: %s', e.message);
end
if ~isa(header, 'recon.msgpack.Map')
    error('recon:format:header', 'The header is not a msgpack map');
end
end

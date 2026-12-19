function t = parse(text)
%PARSE  Parses a recon transform string (CLARIFICATIONS.md section 8).
%   T = recon.transform.parse(TEXT) returns
%     []                                          for no transform: [], '' or only spaces
%     struct('kind', 'inv')                       for "inv"
%     struct('kind', 'aff', 'scale', S, 'offset', O)   for "aff(S,O)", meaning x*S + O
%   Spaces (U+0020 only) are ignored anywhere (8.1.1). Numbers use '.' whatever the locale
%   (8.1.2). Anything else raises recon:transform:invalid: a reader should report it and either
%   return the base values untransformed or refuse that variable alone (8.3).
%
%   See also recon.transform.apply, recon.transform.to_text.

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

if isa(text, 'string') && isscalar(text)
    text = char(text);
end
if isa(text, 'double') && isempty(text)
    t = [];
    return
end
if ~ischar(text) || (~isempty(text) && size(text, 1) ~= 1)
    error('recon:transform:invalid', 'A transform must be a string, not %s', class(text));
end
s = text(text ~= ' ');
if isempty(s)
    t = [];
    return
end
if strcmp(s, 'inv')
    t = struct('kind', 'inv');
    return
end
number = '([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)';
tokens = regexp(s, ['^aff\(' number ',' number '\)$'], 'tokens', 'once');
if isempty(tokens)
    error('recon:transform:invalid', ...
        'Invalid transform "%s": expected "inv" or "aff(scale,offset)"', text);
end
% str2double reads '.' as the decimal point in every locale
t = struct('kind', 'aff', 'scale', str2double(tokens{1}), 'offset', str2double(tokens{2}));
end

function opts = writer_options(args, names)
%WRITER_OPTIONS  Name-value options for the writers: a struct with a field per allowed NAME.
%   Names match case-insensitively; options not given are [].

% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

opts = struct();
for k = 1:numel(names)
    opts.(names{k}) = [];
end
if mod(numel(args), 2) ~= 0
    error('recon:arguments', 'Options come in name-value pairs');
end
for k = 1:2:numel(args)
    j = find(strcmpi(char(args{k}), names), 1);
    if isempty(j)
        error('recon:arguments', 'Unknown option "%s"', char(args{k}));
    end
    opts.(names{j}) = args{k + 1};
end
end

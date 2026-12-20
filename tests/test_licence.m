% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_licence()
tests = {@licence_file, @source_headers, @package_metadata};
end

function licence_file()
text = read_text(fullfile(repo_root(), 'LICENSE'));
expect_true(~isempty(strfind(text, 'MIT License')), 'LICENSE is not the MIT licence');
expect_true(~isempty(strfind(text, 'Copyright (c) 2026 CAE Tech Limited')), ...
    'LICENSE does not name CAE Tech Limited');
end

function source_headers()
% Every M-file and script carries the copyright line and the SPDX identifier at its top, or
% after its help text (up to line 80)
root = repo_root();
files = [m_files(fullfile(root, 'toolbox')), m_files(fullfile(root, 'tests')), ...
    m_files(fullfile(root, 'tools'))];
scripts = dir(fullfile(root, 'tools', 'recon-*'));
for k = 1:numel(scripts)
    files{end + 1} = fullfile(root, 'tools', scripts(k).name); %#ok<AGROW>
end
expect_true(numel(files) > 50, 'only %d files found', numel(files));
missing = {};
for k = 1:numel(files)
    lines = regexp(read_text(files{k}), '\r?\n', 'split');
    top = strjoin(lines(1:min(end, 80)), sprintf('\n'));
    if isempty(strfind(top, 'Copyright (c) 2026 CAE Tech Limited')) || ...
            isempty(strfind(top, 'SPDX-License-Identifier: MIT'))
        missing{end + 1} = files{k}(numel(root) + 2:end); %#ok<AGROW>
    end
end
expect_true(isempty(missing), 'no copyright header: %s', strjoin(missing, ', '));
end

function package_metadata()
% The MATLAB toolbox and the Octave package name the same holder and licence as LICENSE
root = repo_root();
octave = read_text(fullfile(root, 'tools', 'package_octave.m'));
for line = {'License: MIT', 'Author: CAE Tech Limited', 'Maintainer: CAE Tech Limited'}
    expect_true(~isempty(strfind(octave, line{1})), 'package_octave.m lacks "%s"', line{1});
end
toolbox = read_text(fullfile(root, 'tools', 'package_toolbox.m'));
for line = {'opts.AuthorName = ''CAE Tech Limited''', 'opts.AuthorCompany = ''CAE Tech Limited''', ...
        'MIT licence, Copyright (c) 2026 CAE Tech Limited', 'recon.version()'}
    expect_true(~isempty(strfind(toolbox, line{1})), 'package_toolbox.m lacks "%s"', line{1});
end
expect_true(~isempty(strfind(octave, 'recon.version()')), 'package_octave.m does not read recon.version()');
end

function root = repo_root()
root = fileparts(fileparts(mfilename('fullpath')));
end

function files = m_files(folder)
files = {};
entries = dir(folder);
for k = 1:numel(entries)
    name = entries(k).name;
    if any(strcmp(name, {'.', '..', 'fixtures'}))
        continue
    end
    path = fullfile(folder, name);
    if entries(k).isdir
        files = [files, m_files(path)]; %#ok<AGROW>
    elseif numel(name) > 2 && strcmp(name(end - 1:end), '.m')
        files{end + 1} = path; %#ok<AGROW>
    end
end
end

function text = read_text(path)
fid = fopen(path, 'r');
expect_true(fid >= 0, 'cannot open %s', path);
text = fread(fid, [1, Inf], '*char');
fclose(fid);
end

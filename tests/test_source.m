% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_source()
tests = {@file_reads, @file_missing, @memory_reads, @ranges_checked, @from_dispatch, ...
    @fixture_headers, @url_with_range, @url_without_range, @url_past_end, @url_read_all, ...
    @url_missing};
end

function file_reads()
path = fixture('wall-basic', 'basic.wll');
s = recon.source.File(path);
whole = read_file(path);
expect_same(byteCount(s), numel(whole));
expect_same(read(s, 0, 14), uint8('recon:wall:v01'));
expect_same(read(s, 5, 4), whole(6:9));
expect_same(read(s, 0, Inf), whole);
expect_same(readAll(s), whole);
% fewer bytes only where the file ends
expect_same(read(s, numel(whole) - 2, 10), whole(end - 1:end));
expect_same(read(s, numel(whole), 10), zeros(1, 0, 'uint8'));
expect_same(read(s, numel(whole) + 100, 10), zeros(1, 0, 'uint8'));
expect_same(read(s, 3, 0), zeros(1, 0, 'uint8'));
end

function file_missing()
expect_error(@() recon.source.File(fullfile(tempdir, 'no-such-recon-file.mld')), 'recon:source:notFound');
expect_error(@() recon.source.File(tempdir), 'recon:source:notFound');
end

function memory_reads()
s = recon.source.Memory(uint8(1:10));
expect_same(read(s, 0, 3), uint8([1 2 3]));
expect_same(read(s, 8, 5), uint8([9 10]));
expect_same(read(s, 10, 5), zeros(1, 0, 'uint8'));
expect_same(byteCount(s), 10);
expect_same(readAll(recon.source.Memory(uint8([1; 2]))), uint8([1 2]));
expect_error(@() recon.source.Memory([1 2 3]), 'recon:source:type');
end

function ranges_checked()
s = recon.source.Memory(uint8(1:10));
expect_error(@() read(s, -1, 2), 'recon:source:range');
expect_error(@() read(s, 1.5, 2), 'recon:source:range');
expect_error(@() read(s, 0, -1), 'recon:source:range');
expect_error(@() read(s, Inf, 1), 'recon:source:range');
end

function from_dispatch()
path = fixture('wall-basic', 'basic.wll');
expect_true(isa(recon.source.from(path), 'recon.source.File'));
expect_true(isa(recon.source.from(uint8([1 2])), 'recon.source.Memory'));
expect_true(isa(recon.source.from('https://example.com/a.mld'), 'recon.source.Url'));
expect_true(isa(recon.source.from('HTTP://example.com/a.mld'), 'recon.source.Url'));
m = recon.source.Memory(uint8(1));
expect_true(isa(recon.source.from(m), 'recon.source.Memory'));
expect_same(readAll(recon.source.from(m)), uint8(1));
expect_error(@() recon.source.from(42), 'recon:source:type');
expect_error(@() recon.source.Url('ftp://example.com/a'), 'recon:source:url');
end

function fixture_headers()
% Every fixture's header decodes as a map (melds: the 18 fixed bytes give its length)
dirs = dir(fixture());
for d = 1:numel(dirs)
    files = [dir(fullfile(fixture(), dirs(d).name, '*.mld')); dir(fullfile(fixture(), dirs(d).name, '*.wll'))];
    for f = 1:numel(files)
        if strncmp(dirs(d).name, 'error-', 6) || strncmp(dirs(d).name, 'legacy-crecon-broken', 20)
            continue
        end
        s = recon.source.from(fullfile(fixture(), dirs(d).name, files(f).name));
        fixed = read(s, 0, 18);
        len = double(swapbytes(typecast(fixed(15:18), 'uint32')));
        header = recon.msgpack.decode(read(s, 18, len));
        expect_true(isa(header, 'recon.msgpack.Map'), '%s: header is a %s', files(f).name, class(header));
    end
end
end

function url_with_range()
base = server();
s = recon.source.Url([base '/range/meld-float64/float64.mld']);
whole = read_file(fixture('meld-float64', 'float64.mld'));
expect_same(read(s, 0, 18), whole(1:18));
expect_same(read(s, 18, 20), whole(19:38));
expect_same(s.Requests, 2);
expect_true(isnan(byteCount(s)), 'the size is unknown until the whole file is fetched');
% a short answer past the start is checked with one request for the whole file
expect_same(read(s, numel(whole) - 5, 100), whole(end - 4:end));
expect_same(s.Requests, 4);
expect_same(byteCount(s), numel(whole));
end

function url_without_range()
% A server that ignores Range sends the whole file once; later reads come from it
base = server();
whole = read_file(fixture('meld-float64', 'float64.mld'));
s = recon.source.Url([base '/norange/meld-float64/float64.mld']);
expect_same(read(s, 0, 18), whole(1:18));
expect_same(read(s, 18, 20), whole(19:38));
expect_same(byteCount(s), numel(whole));
expect_same(s.Requests, 1);
% the first read at a later offset is recognised too
s = recon.source.Url([base '/norange/meld-float64/float64.mld']);
expect_same(read(s, 100, 10), whole(101:110));
expect_same(read(s, 0, 4), whole(1:4));
end

function url_past_end()
base = server();
whole = read_file(fixture('meld-float64', 'float64.mld'));
for mode = {'range', 'norange'}
    s = recon.source.Url([base '/' mode{1} '/meld-float64/float64.mld']);
    expect_same(read(s, 0, 18), whole(1:18), mode{1});
    expect_same(read(s, numel(whole) + 10, 5), zeros(1, 0, 'uint8'), mode{1});
    expect_same(read(s, numel(whole) - 3, 10), whole(end - 2:end), mode{1});
end
% a whole file shorter than the first read
s = recon.source.Url([base '/range/meld-float64/float64.mld']);
expect_same(read(s, 0, 1e6), whole);
expect_same(byteCount(s), numel(whole));
end

function url_read_all()
base = server();
whole = read_file(fixture('wall-basic', 'basic.wll'));
s = recon.source.from([base '/range/wall-basic/basic.wll']);
expect_same(readAll(s), whole);
expect_same(read(s, 3, 4), whole(4:7));
expect_same(s.Requests, 1);
end

function url_missing()
base = server();
s = recon.source.Url([base '/range/no-such-file.mld']);
threw = false;
try
    read(s, 0, 18);
catch
    threw = true;
end
expect_true(threw, 'reading a missing URL should fail');
end

function base = server()
base = getenv('RECON_TEST_HTTP');
if isempty(base)
    skip_test('RECON_TEST_HTTP is not set (start tests/http_server.py tests/fixtures)');
end
end

function p = fixture(varargin)
p = fullfile(fileparts(mfilename('fullpath')), 'fixtures', varargin{:});
end

function bytes = read_file(path)
fid = fopen(path, 'r');
bytes = reshape(fread(fid, Inf, '*uint8'), 1, []);
fclose(fid);
end

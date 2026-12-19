classdef Url < handle
    %URL  The bytes of a file on a web server, read with HTTP Range requests.
    %   S = recon.source.Url(URL) makes a source over URL (http or https). Each read asks for
    %   just the bytes it needs, so opening a meld fetches its header and reading a variable
    %   fetches that variable's block (CLARIFICATIONS.md 10).
    %   S = recon.source.Url(URL, 'Timeout', SECONDS, 'HeaderFields', {NAME, VALUE; ...}) also
    %   sets the request timeout (default 30) and extra request headers, such as Authorization.
    %
    %   A server that ignores Range and sends the whole file is handled: the whole file is kept
    %   and later reads are served from it. MATLAB's and Octave's webread do not give the HTTP
    %   status, so this is found from the length of what comes back: more than was asked for is
    %   the whole file. A short answer past the start of the file, or one that starts with the
    %   file's own first bytes, is checked with one request for the whole file.
    %
    %   Url methods:
    %     read      - BYTES = read(S, OFFSET, N): up to N bytes from the 0-based OFFSET
    %     readAll   - every byte of the file (one request, kept)
    %     byteCount - the file's size once known, else NaN
    %
    %   See also recon.source.from, recon.source.File, recon.source.Memory.

    % Copyright (c) 2026 CAE Tech Limited
    % SPDX-License-Identifier: MIT

    properties (SetAccess = private)
        % The URL (a property may not share the class's name)
        Address
        Timeout = 30
        HeaderFields = cell(0, 2)
        % Requests made, for tests and diagnostics
        Requests = 0
    end

    properties (Access = private)
        Whole = []      % the whole file, once a server has sent it
        HaveWhole = false
        First = []      % the bytes read from offset 0, to recognise a server ignoring Range
    end

    methods
        function s = Url(url, varargin)
            if isa(url, 'string')
                url = char(url);
            end
            if ~ischar(url) || isempty(regexpi(url, '^https?://', 'once'))
                error('recon:source:url', 'Not an http or https URL: %s', char(url));
            end
            s.Address = url;
            if mod(numel(varargin), 2) ~= 0
                error('recon:source:arguments', 'Options must be name-value pairs');
            end
            for k = 1:2:numel(varargin)
                switch lower(varargin{k})
                    case 'timeout'
                        s.Timeout = varargin{k + 1};
                    case 'headerfields'
                        s.HeaderFields = varargin{k + 1};
                    otherwise
                        error('recon:source:arguments', 'Unknown option %s', varargin{k});
                end
            end
        end

        function bytes = read(s, offset, n)
            %READ  Up to N bytes from the 0-based OFFSET: fewer only where the file ends.
            recon.source.check_range(offset, n);
            if n == 0
                bytes = zeros(1, 0, 'uint8');
                return
            end
            if ~s.HaveWhole
                if isfinite(n)
                    range = sprintf('bytes=%d-%d', offset, offset + n - 1);
                else
                    range = sprintf('bytes=%d-', offset);
                end
                try
                    r = fetch(s, range);
                catch err
                    if offset == 0
                        rethrow(err);
                    end
                    % Past the end (416), or a server that refuses ranges: fetch it all
                    loadWhole(s);
                    bytes = slice(s.Whole, offset, n);
                    return
                end
                if numel(r) > n
                    keep(s, r);
                elseif offset == 0
                    if numel(r) < n
                        keep(s, r); % shorter than asked: this is the whole file
                    else
                        s.First = r;
                    end
                    bytes = r;
                    return
                elseif numel(r) < n || startsLikeFile(s, r)
                    loadWhole(s);
                else
                    bytes = r;
                    return
                end
            end
            bytes = slice(s.Whole, offset, n);
        end

        function bytes = readAll(s)
            %READALL  Every byte of the file, fetched once and kept.
            loadWhole(s);
            bytes = s.Whole;
        end

        function n = byteCount(s)
            %BYTECOUNT  The file's size once the whole file has been fetched, else NaN.
            if s.HaveWhole
                n = numel(s.Whole);
            else
                n = NaN;
            end
        end
    end

    methods (Access = private)
        function r = fetch(s, range)
            headers = s.HeaderFields;
            if ~isempty(range)
                headers = [headers; {'Range', range}];
            end
            args = {'Timeout', s.Timeout};
            if ~isempty(headers)
                args = [args, {'HeaderFields', headers}];
            end
            s.Requests = s.Requests + 1;
            if recon.internal.is_octave()
                % Octave's webread returns the body as characters, one per byte
                r = webread(s.Address, weboptions(args{:}));
            else
                r = webread(s.Address, weboptions(args{:}, 'ContentType', 'binary'));
            end
            r = reshape(uint8(r), 1, []);
        end

        function loadWhole(s)
            if ~s.HaveWhole
                keep(s, fetch(s, ''));
            end
        end

        function keep(s, r)
            s.Whole = r;
            s.HaveWhole = true;
        end

        function tf = startsLikeFile(s, r)
            % An answer for a later offset that begins with the file's own first bytes is
            % probably the whole file from a server ignoring Range
            k = min([numel(s.First), numel(r), 14]);
            tf = k > 0 && isequal(r(1:k), s.First(1:k));
        end
    end
end

function bytes = slice(whole, offset, n)
last = min(offset + n, numel(whole));
bytes = whole(offset + 1:last);
if isempty(bytes)
    bytes = zeros(1, 0, 'uint8');
end
end

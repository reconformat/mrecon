% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_conformance()
%TEST_CONFORMANCE  recon-spec's fixtures (tests/fixtures), one case each, read from files.
%   Each is read with recon.open and compared with its expected.json or checks.json as
%   recon-spec's tools/compare.py does; truncated walls must say so, error fixtures must be
%   refused, the bzip2 meld must give its header and refuse its data (D9, 7.6), gzip melds
%   are read in full, and the unknown codec's header opens but its data is refused (7.5).
tests = {@wall_basic, @wall_full, @wall_interleaved, @wall_tolerant, @wall_truncated_entry, ...
    @wall_truncated_length, @wall_empty, @meld_float64, @meld_float32, @meld_compressed, ...
    @meld_types, @meld_unicode, @meld_empty, @meld_jrecon_style, @meld_wide_reservation, ...
    @meld_tolerant, @legacy_pyrecon_py2_meld, @legacy_crecon_wall, @legacy_crecon_broken_wall, ...
    @error_bad_identifier, @meld_gzip, @meld_gzip_shuffle, @error_unknown_codec};
end

function wall_basic()
check_fixture('wall-basic');
end

function wall_full()
check_fixture('wall-full');
end

function wall_interleaved()
check_fixture('wall-interleaved');
end

function wall_tolerant()
check_fixture('wall-tolerant');
end

function wall_truncated_entry()
check_fixture('wall-truncated-entry');
end

function wall_truncated_length()
check_fixture('wall-truncated-length');
end

function wall_empty()
check_fixture('wall-empty');
end

function meld_float64()
check_fixture('meld-float64');
end

function meld_float32()
check_fixture('meld-float32');
end

function meld_compressed()
check_fixture('meld-compressed');
end

function meld_types()
check_fixture('meld-types');
end

function meld_unicode()
check_fixture('meld-unicode');
end

function meld_empty()
check_fixture('meld-empty');
end

function meld_jrecon_style()
check_fixture('meld-jrecon-style');
end

function meld_wide_reservation()
check_fixture('meld-wide-reservation');
end

function meld_tolerant()
check_fixture('meld-tolerant');
end

function legacy_pyrecon_py2_meld()
check_fixture('legacy-pyrecon-py2-meld');
end

function legacy_crecon_wall()
check_fixture('legacy-crecon-wall');
end

function legacy_crecon_broken_wall()
check_fixture('legacy-crecon-broken-wall');
end

function error_bad_identifier()
check_fixture('error-bad-identifier');
end

function meld_gzip()
check_fixture('meld-gzip');
end

function meld_gzip_shuffle()
check_fixture('meld-gzip-shuffle');
end

function error_unknown_codec()
check_fixture('error-unknown-codec');
end

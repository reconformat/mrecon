# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`mrecon` is the MATLAB and GNU Octave implementation of the recon simulation-results formats
(wall and meld). The format is specified in `../recon-spec/SPEC.md` plus the normative
`../recon-spec/CLARIFICATIONS.md`. Sibling implementations: `../pyrecon` (reference), `../jrecon`
(Java), `../crecon` (C), `../tsrecon` (TypeScript). The work plan is `../PLAN.md`, phase M.

Decisions: D7 one pure M-code implementation for MATLAB and Octave (no MEX, no Java), with
vectorised fast paths; D10 repo `mrecon`, toolbox and Octave package `recon`, functions in a
`+recon` namespace; D11 MATLAB R2022b+, Octave 8+, no MATLAB-only features Octave lacks
(`dictionary`, `arguments` blocks, string arrays in the library code).

## Layout

- `toolbox/` is what goes on the path; it holds only `+recon/` (a test checks this).
  `recon.version()` is the single source of the version (packages read it).
  `+recon/+internal/` is not public API (`is_octave`).
- `toolbox/+recon/+msgpack/`: `unpack(bytes, pos)` (one value; arrays are 1xN cells so a
  one-element array stays an array; maps are `Map`; ints `int64`, or `uint64` only above
  int64's range; ext refused; containers longer than the bytes left refused before
  allocating), `decode` (exactly one value), `unpack_column` (an array of scalars as one typed
  row vector, see Performance), `encode` (`double` always float 64, `uint8` always bin, integer
  scalars smallest format, integer vectors fixint or int 64), `Map` (handle class; keys in file
  order; a repeated key keeps its first position and last value, as pyrecon's dict; a
  `containers.Map` index built on the first lookup in a map of more than 16 keys).
- `toolbox/+recon/+source/`: `File` (opens, seeks and reads per call: nothing stays open),
  `Memory`, `Url` (Range requests through `webread`, which in neither MATLAB nor Octave gives
  the status: more bytes than asked = the server ignored Range, keep the whole file; a short
  answer past offset 0, or one starting with the file's first bytes, = fetch the whole file to
  be sure; an error past offset 0 (416) = fetch the whole file), `from` (path, URL, uint8 or a
  source). All read `(offset, n)` with 0-based offsets, returning fewer bytes only at the end.
- `toolbox/+recon/+transform/`: `parse` (grammar of CLARIFICATIONS 8.1 by regexp after removing
  U+0020, `str2double` is locale-independent), `apply` (8.2; integers negate into int64 exactly,
  else doubles), `to_text` (shortest of %.15g-%.17g that reads back).
- `toolbox/+recon/+internal/utf8_decode.m`: invalid UTF-8 becomes U+FFFD per maximal subpart,
  as Python's "replace" (Octave's `native2unicode` throws on it instead).
- `tests/`: `run_tests.m` (MATLAB or Octave; returns the failure count; `run_tests('installed')`
  uses an installed package; `'filter', TEXT`), `list_tests.m`, `MreconTests.m` (matlab.unittest
  bridge: one parameterised test per case). Each `test_*.m` is a function returning a cell of
  handles to its local functions, a form both run. Helpers: `expect_same` (class, size and
  value: `int64(1)` is not `1`), `expect_error(fn, id)`, `expect_true`, `skip_test`, `hex`.
- `tools/package_toolbox.m` (`.mltbx`, needs R2023a+ to build; identifier
  `7341bfae-9fe7-43d1-bfff-040d8fef3553`, never change it) and `tools/package_octave.m`
  (`recon-<version>.tar.gz`: `DESCRIPTION` needs `Categories` when there is no `INDEX`), both
  into `build/`.

## Performance

Octave has no JIT: each function call costs microseconds and each loop iteration tens of them,
so hot paths avoid both. `unpack` reads scalars with reversed indexing and `typecast` (Octave's
`swapbytes` is an M-file) and reads short map keys inline. `unpack_column` converts a column
of one fixed-width format with one `typecast`; mixed formats (compact integers) find each
element's start by pointer doubling (`next(i) = i + size(b(i))` for every byte at once, then
`log2(n)` jumps), then convert each format at once. A million mixed integers: 0.5 s in Octave
(21 s with a loop). The 929 KB header of `fullRobot.mld` (3,135 variables): 4.7 s in Octave,
most of it making 11,814 `Map` objects.

`tests/fixtures/` is recon-spec's `fixtures/` (a37d51b). The URL tests use
`tests/http_server.py` (Range under `/range/`, ignored under `/norange/`) and skip without
`RECON_TEST_HTTP`.

## Running locally

There is no MATLAB here. A portable Octave 11.3 can be unpacked from
`https://ftp.gnu.org/gnu/octave/windows/octave-11.3.0-w64.zip` (check its `.sig` against
`gnu-keyring.gpg`); run `octave-cli.exe --no-gui --eval "cd tests; exit(run_tests() > 0)"`.
MATLAB is covered by CI only.

## Conventions

- Every file starts (or, for functions with help text, continues after the help block) with
  `% Copyright (c) 2026 CAE Tech Limited` and `% SPDX-License-Identifier: MIT`.
- Errors have identifiers `recon:<area>:<what>`; tests check identifiers, not messages.
- Octave differences met so far: characters are UTF-8 bytes (MATLAB's are UTF-16), double quotes
  make char vectors, handle objects have no `==`, an `onCleanup` cannot be `delete`d, and
  `weboptions` has no `ContentType 'binary'`.

## CI

`.github/workflows/ci.yml` (every test job serves `tests/fixtures` for the URL tests): MATLAB R2022b and latest on Linux, latest on Windows
(`matlab-actions/setup-matlab@v3`, `run-command@v3`); Octave 8 from Ubuntu 24.04's apt and
Octave 11 from the `gnuoctave/octave:11.3.0` image; the `.mltbx` and the Octave package built,
installed and tested, uploaded as artifacts. No macOS (free-plan runners never start).

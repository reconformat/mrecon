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
- `tests/`: `run_tests.m` (MATLAB or Octave; returns the failure count; `run_tests('installed')`
  uses an installed package; `'filter', TEXT`), `list_tests.m`, `MreconTests.m` (matlab.unittest
  bridge: one parameterised test per case). Each `test_*.m` is a function returning a cell of
  handles to its local functions, a form both run. Helpers: `expect_same` (class, size and
  value: `int64(1)` is not `1`), `expect_error(fn, id)`, `expect_true`, `skip_test`, `hex`.
- `tools/package_toolbox.m` (`.mltbx`, needs R2023a+ to build; identifier
  `7341bfae-9fe7-43d1-bfff-040d8fef3553`, never change it) and `tools/package_octave.m`
  (`recon-<version>.tar.gz`: `DESCRIPTION` needs `Categories` when there is no `INDEX`), both
  into `build/`.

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

`.github/workflows/ci.yml`: MATLAB R2022b and latest on Linux, latest on Windows
(`matlab-actions/setup-matlab@v3`, `run-command@v3`); Octave 8 from Ubuntu 24.04's apt and
Octave 11 from the `gnuoctave/octave:11.3.0` image; the `.mltbx` and the Octave package built,
installed and tested, uploaded as artifacts. No macOS (free-plan runners never start).

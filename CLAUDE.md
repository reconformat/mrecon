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
  `recon.version()` is the single source of the version (packages and release.yml read it).
  `+recon/+internal/` is not public API (`is_octave`).
- `toolbox/+recon/+msgpack/`: `unpack(bytes, pos)` (one value; arrays are 1xN cells so a
  one-element array stays an array; maps are `Map`; ints `int64`, or `uint64` only above
  int64's range; ext refused; containers longer than the bytes left refused before
  allocating), `decode` (exactly one value), `unpack_column` (an array of scalars as one typed
  row vector, see Performance), `encode` (`double` always float 64, `uint8` always bin, integer
  scalars smallest format, integer vectors fixint or int 64), `Map` (handle class; keys in file
  order; a repeated key keeps its first position and last value, as pyrecon's dict; a
  `containers.Map` index built on the first lookup in a map of more than 20,000 keys: below that
  `strcmp` over the keys is faster in Octave, whose `containers.Map` is M-code).
- `toolbox/+recon/+source/`: `File` (opens, seeks and reads per call: nothing stays open),
  `Memory`, `Url` (Range requests through `webread`, which in neither MATLAB nor Octave gives
  the status: more bytes than asked = the server ignored Range, keep the whole file; a short
  answer past offset 0, or one starting with the file's first bytes, = fetch the whole file to
  be sure; an error past offset 0 (416) = fetch the whole file), `from` (path, URL, uint8 or a
  source). All read `(offset, n)` with 0-based offsets, returning fewer bytes only at the end.
- `toolbox/+recon/+transform/`: `parse` (grammar of CLARIFICATIONS 8.1 by regexp after removing
  U+0020, `str2double` is locale-independent), `apply` (8.2; integers negate into int64 exactly,
  else doubles), `to_text` (shortest of %.15g-%.17g that reads back).
- Readers (M3): `openMeld` → `MeldReader` (`Metadata`, `Codec`, `Compressed`, `TableNames`,
  `ObjectNames`, `table`, `object`, `tableOf`, `clearCache`), `MeldTable` (`Variables`, `has`,
  `variableMetadata`, `transform`, `isAvailable`, `data`, `numbers`, `columns`), `MeldObject`
  (`fields`). The header is read in one 64 KiB read (a second if bigger); each block is read when
  asked for; `columns` reads blocks within 16 KiB of each other in one read. Decoded columns are
  cached untransformed by `offset:length:filter` (aliases share their signal's block), bounded
  by `CacheBytes` (64 MiB, counted in decompressed bytes). `i`/`l` not unsigned integers →
  missing (6.4, `recon:data:missing`). Codecs (M9, CLARIFICATIONS 7): `Codec` is `'none'`
  (comp absent/nil/false), `'bzip2'` (true: data → `recon:data:compressed`, D9 kept by D12),
  `'gzip'` (read: see Performance), an unknown string as is (`'"none"'` etc. for strings that
  would collide with these names) or `'?'` for any other value; unknown → data and object
  fields raise `recon:data:codec`, the header opens (7.5). `comp: 1` is not bzip2 (`islogical`
  is checked, not `isequal`). `Compressed` = `Codec` is not `'none'`. `f` in a toff entry:
  absent → none, `"shuffle"` with a string comp → `+internal/shuffle(bytes, true)` after
  decompression (one reshape and transpose), anything else → `recon:data:filter` (objects
  ignore `f`); a shuffled block that is not a column of one float width → `recon:format:column`. `openWall` → `Wall` (`Truncated`,
  `Corrupt`, `refresh` for growing files), `WallTable` (as MeldTable plus `Signals`, `Aliases`,
  `aliasOf`, `RowCount`), `WallObject`. `recon.open` picks by identifier. `data` gives N-by-1
  columns: double when a double holds every value exactly, int64/uint64 beyond 2^53, logical,
  else cell (`+internal/present_column`). Invalid transforms warn once and read untransformed.
- Writers (M4), as tsrecon's: declare (`addTable`, `addSignal(name, 'Metadata', m, 'Float32',
  tf)`, `addAlias(name, of, 'Transform', t)`, `addObject`), `finalize` (writes the header), data,
  `close`. Shared declarations in `+internal/TableDefinition.m` (one namespace for tables and
  objects, 4.1; aliases of signals only, 5.2.1; transforms checked, 8.1; `prepare`: single →
  double unless `Float32`, uint8 → uint16 so it is not bin). `WallWriter`: entries buffered to
  `FlushBytes` (64 KiB), each flush opens the file to append and closes it (MATLAB has no
  `fflush`), so readers see every flushed row; `addRow` (vector, cell or struct; numeric rows go
  through `addRows`), `addRows` (a matrix encoded with one typecast when all columns share a
  format); a refused row leaves nothing. `MeldWriter`: header built from parts with `i`/`l` as
  9-byte `fixstr "????????"` placeholders, rewritten at `close` as 9-byte uint 64s (same length,
  no padding); `write(signal, values)` once per signal, one length per table (5.3.4), a
  one-value column still an array; aliases share their signal's block with `t`; `close` refuses
  unwritten data unless `'AllowMissing', true`. `'Compress', true` (or `'gzip'`; `Codec`
  property) writes `comp: "gzip"`; `'Shuffle'` (default: on when compressing; refused
  without) sets `"f": "shuffle"` on non-empty double/single columns (`MeldTableWriter.Filtered`;
  an alias copies its signal's). Blocks are numbered (`Locations` hold ids, `Places(:, id)` is
  [offset; length] once written); compressed blocks wait in `Pending` until 16 MiB, then
  `+internal/gzip_blocks` compresses them together. The header is reserved at `finalize` as if
  every variable had `f`, and rewritten at `close` possibly shorter, with the length field
  updated and zero padding (6.2). `wall2meld(wall, path, ...)` and `save` pass
  `Compress`/`Shuffle` on (`save` refuses them for a wall). bzip2 is never written.
  `wall2meld` keeps stored types
  (`WallTable.raw`: int64 stays integer, single stays float 32) and leaves out, with a warning,
  aliases it cannot store. fmeta/tmeta/vmeta and meld `comp` (`false` unless compressing)
  are always written.
- Converters (M5): `recon.save(path, data)` → `+internal/collect.m` (data → table structs:
  name, names, columns, vmeta, tmeta) → MeldWriter or WallWriter (`.wll` or `'Format'`).
  `collect` turns time series into leaves (name, time or `[]`, columns), groups leaves by
  `isequal` time (untimed: by length) into tables named NAME or NAME_K, adds `time` first.
  SimulationOutput: every `who` entry, `tout` as the time of array-format outputs, model info
  into fmeta. Signal-like objects are anything with a `Values` property (Signal, State, ...);
  names from `Name`, else BlockPath's last block + `:port`; a timeseries named "unnamed" takes
  the given name. Structs: "structure with time" (`time` + `signals`), else vector fields by
  length plus other fields recursively (what `load` gives). vmeta keys `units`, `desc` (as
  pyrecon's dsres2meld), `block`, `port`. `toTimetable`/`toDataset` pick time by
  `+internal/time_variable` ("time" any case, "t", else first). Octave tests the struct paths
  only; timeseries/timetable/table tests skip in Octave, Simulink tests need Simulink (CI's
  "MATLAB latest on ubuntu-latest" job installs it).
- M6 (both MATLAB and Octave): a matrix to `recon.save` is a table of columns (`'Time'`,
  `'Names'`; a matrix with a column per sample is transposed); struct fields may be matrices
  (a row per sample, NAME[K]), and a vector field `time`/`Time`/`t` comes first and transposes
  matrices with a column per its sample. A struct variable of the same length as the time joins
  its table (NAME.FIELD). Back: `toStruct` (fields from `+internal/field_names`: non
  `[A-Za-z0-9_]` → `_`, leading non-letter or keyword gets `x`, unique `_K`, second output the
  real names) and `toMatrix` ([values, time, names], numeric only). `names(keep)` of a 1x1 cell
  is 0x0 in Octave when nothing is kept: reshape to 1x0. v7.3 `.mat` tests run in MATLAB only.
- `+internal/parse_wall.m`: one loop over runs of equal-length entries (a run is checked at
  once, so a table's rows cost one iteration), then everything vectorised: entries
  whose shape is `{str: [scalars]}` are matched to declared names by comparing key bytes, the
  k-th value of every row of a table is located in one step (`scalar_sizes` at those
  positions), and each column converted at once (`convert_scalars`, shared with
  `unpack_column`). Other entries (nested values, several keys, undeclared names) are decoded
  one at a time and merged by entry order. The first entry that fails stops reading (9.2): no
  rows from it or after it. 100 000 rows × 20 doubles: 1.1 s in Octave. An empty column
  is `zeros(0, 1)` whatever it decoded as.
- `toolbox/+recon/+internal/utf8_decode.m`: invalid UTF-8 becomes U+FFFD per maximal subpart,
  as Python's "replace" (Octave's `native2unicode` throws on it instead).
- S3 / M8: `recon.dump` (one `columns` call per table, so one gunzip; canonical JSON as UTF-8 bytes; 64-bit integers printed exactly by
  16-bit limbs, as Octave divides and prints uint64 through doubles), `+internal/write_scenario`
  (a recon-spec matrix scenario: float32 signals use `'Float32'`, every scenario is supported),
  `+internal/cli` (exit status), and `tools/recon-dump`, `tools/recon-write` (shell scripts
  through `tools/recon-run`: octave-cli, `OCTAVE` to choose one, `RECON_MATLAB` for
  `matlab -batch`). `tests/test_dump.m` dumps every fixture and parses it back.
- `tests/`: `test_conformance.m` runs every recon-spec fixture (one case each, `check_fixture`:
  `read_json` keeps 64-bit integers exact, `canonical` builds the fixtures' canonical form,
  `expect_canonical` compares as `tools/compare.py` does); `build_wall`/`build_meld` write test
  files (placeholders `'i:K'`/`'l:K'` for block K), `CountingSource` counts reads, `map(k, v, ...)`
  makes a Map, `test_writers.m` rewrites every fixture with the writers (walls also through
  `wall2meld`) and compares with expected.json, `expect_warning(fn, id)` (turns the warning on and captures it with `evalc`:
  a warning that is off sets no `lastwarn` in MATLAB or Octave 8). `run_tests.m` (MATLAB or Octave; returns the failure count; `run_tests('installed')`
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

gzip (M9, D7: no Java or MEX of our own). Two decoders, benchmarked in Octave 11.3 on Windows:
(a) the platform's `gunzip` through a temporary folder, (b) an M-code inflate. Reading uses (a)
with (b) as fallback: `+internal/gunzip_blocks` writes all the members a `columns` call needs
one after another into one file (`tempname` folder, removed by `onCleanup`), runs one gunzip
(Octave: `gunzip(folder, parent)`, which runs one `gzip -d -k -f -r` process; MATLAB's is built
in), and splits the output by each member's ISIZE; sizes that do not add up (a corrupt member,
or bytes after one, which Java's gunzip ignores) or any failure → (b) per block, which names
the corrupt block (`recon:data:corrupt`). Batches under 4 KiB compressed skip (a). (a) costs
0.25-0.4 s per call whatever the size (one process; per-file I/O on Windows is ~4-12 ms, so one
file, not one per block). (b) `+internal/inflate`: 15-bit window values for every bit of the
next 64 KiB by `conv`, 32768-entry symbol/length tables built at once, one lookup per code;
31 KB/s of output for literal-heavy data (float 64 unshuffled), 170 KB/s shuffled, 0.8-1.3 MB/s
with long matches; 3 ms for a small block. `+internal/crc32` is vectorised (per-byte table
values joined pairwise by "shift by 2^K bytes" maps, kept persistently). Octave trap: never
assign `out(a:b) = out(c:d)`: a range index makes a slice sharing `out`, and the assignment
then copies all of `out` (inflate was quadratic until it used `mod(...)` index vectors).
fullRobot.mld (2 tables, 5,901 columns, 3,414 blocks of ~600 bytes) rewritten as gzip+shuffle:
all columns (one `columns` per table) 13.1 s vs 12.6 s uncompressed (14.5 s gzip without
shuffle); through (b) alone ~25 ms a block. 900 KB columns: (a) 0.35 s, (b) 5.3 s shuffled,
29 s unshuffled. Writing uses the platform's `gzip` (`+internal/gzip_blocks`, one call over a
folder of files); blocks under 256 bytes are stored in M-code as a member of one stored deflate
block, since a file round trip costs ~25 ms on Windows and gzip cannot shrink them (fullRobot's
2,766 two-value columns: 100 s through files, 18.7 s now, 12.4 s uncompressed). `recon.save` of
8 x 100,000 doubles: 0.9 s and 4.4 MB gzip+shuffle, 0.12 s and 7.2 MB uncompressed.

`tests/fixtures/` is recon-spec's `fixtures/` (main at 7e7793b; 23 fixtures). `check_fixture`:
bzip2 (`Codec` `'bzip2'`) header only; gzip read fully; `error` + `data_only` (unknown codec):
header opens, data and `recon.dump` raise `recon:data:codec`. `tests/test_gzip.m` covers M9. The URL tests use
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
- Octave differences met so far: `for k = find(x)` runs once with an empty `k` when `find`
  gives 0x1 (it does for `ismember` on an empty cell), so loops use `reshape(find(...), 1, [])`;
  `strcmp('', zeros(1, 0))` is false (decoders make empty strings `''`); no indexing into a call's
  result (`f(x).get(...)`); characters are UTF-8 bytes (MATLAB's are UTF-16), double quotes
  make char vectors, handle objects have no `==`, an `onCleanup` cannot be `delete`d, and
  `weboptions` has no `ContentType 'binary'`.

## CI

`.github/workflows/ci.yml` (every test job serves `tests/fixtures` for the URL tests): MATLAB R2022b and latest on Linux, latest on Windows
(`matlab-actions/setup-matlab@v3`, `run-command@v3`); Octave 8 from Ubuntu 24.04's apt and
Octave 11 from the `gnuoctave/octave:11.3.0` image; the `.mltbx` and the Octave package built,
installed and tested, uploaded as artifacts. No macOS (free-plan runners never start).
`ci.yml` is also `workflow_call`ed by `release.yml`.

## Releasing

`recon.version()` is the version (first release 1.0.0); `CHANGELOG.md` has a `## X.Y.Z` section
per release (the notes; `## Unreleased` on top collects changes). Bump both on a branch, merge,
then tag `main` `vX.Y.Z` and push the tag. `.github/workflows/release.yml`: job `version` reads
`version.m` by sed, fails if the tag is not `v` + it or the CHANGELOG section is empty, uploads
`notes.md`; job `ci` calls `ci.yml` (all test jobs, both packages built, installed, tested and
uploaded as artifacts); job `release` downloads them, checks `recon-X.Y.Z.mltbx` and
`recon-X.Y.Z.tar.gz` exist and the tarball's `DESCRIPTION`/`COPYING`, writes `SHA256SUMS`, and on a
tag runs `gh release create --verify-tag` (published, not draft, so File Exchange's release sync
sees it; `contents: write`, the workflow token, no secrets). On a PR touching the release files
or `workflow_dispatch` it is a dry run (no release). MATLAB File Exchange is set up once by the
user (MathWorks account) to follow GitHub releases: steps in README, Releasing.
`tests/test_licence.m` checks LICENSE, the copyright/SPDX header of every `.m` file and
`tools/recon-*` (within the first 80 lines, so after long help text), and the holder and licence
in both packaging scripts. Octave `DESCRIPTION`: `Author`/`Maintainer: CAE Tech Limited` (pkg
needs the field, not an email).

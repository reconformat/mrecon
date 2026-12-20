# mrecon

The recon toolbox for MATLAB and GNU Octave: read and write
[recon](https://github.com/reconformat/recon-spec) simulation results (wall and meld files),
from local files or over HTTP.

One implementation in plain M-code serves both MATLAB (R2022b and later) and Octave (8 and
later), with no compiled code and no Java. Everything is in the `recon` namespace.

**Status:** 1.0.0, complete and conformant: it passes every recon-spec conformance fixture in
MATLAB and Octave. See [CHANGELOG.md](CHANGELOG.md).

## Getting it

Each [GitHub release](https://github.com/reconformat/mrecon/releases) carries both packages:

- MATLAB: `recon-<version>.mltbx`. Double-click it, or run
  `matlab.addons.toolbox.installToolbox('recon-1.0.0.mltbx')`. Once it is listed on MATLAB
  File Exchange (see [Releasing](#releasing)), the Add-On Explorer finds it too.
- Octave: `recon-<version>.tar.gz`. Run `pkg install recon-1.0.0.tar.gz` (or give `pkg install`
  the release asset's URL), then `pkg load recon`.

From source: clone this repository and put its `toolbox` folder on the path.

```matlab
addpath('mrecon/toolbox')
recon.version()
```

No runtime dependencies beyond MATLAB R2022b or Octave 8: reading and writing gzip melds uses
the `gzip`/`gunzip` functions both already have.

## Reading

```matlab
w = recon.openWall('results.wll');      % or recon.open, for either format
t = w.table(w.TableNames{1});
plot(t.data('time'), t.data('x'))       % N-by-1 columns, transforms applied
t.Variables                             % signals then aliases
t.variableMetadata('x')                 % a recon.msgpack.Map
w.refresh();                            % rows written since, for a wall still being written

m = recon.openMeld('https://example.com/results.mld');   % reads the header only
t = m.table('results');
c = t.columns({'time', 'x', 'y'});      % nearby blocks fetched in one Range request
```

Files are read from a path, an http(s) URL (with `Range` requests where the server honours them;
a meld is never downloaded whole unless the server ignores Range) or bytes in memory.

`data` returns a column: `double` when every value is a number a double holds exactly (float 32
widened), `int64` or `uint64` for integers beyond 2^53, `logical` for booleans and a cell array
otherwise. `numbers` always gives doubles, with nil as NaN.

A wall that ends in an incomplete entry, as one being written does, is read up to its last
complete entry: `Truncated` is true and a `recon:wall:truncated` warning is given, never an
error. A meld variable whose data was never written (an interrupted writer) reports
`isAvailable` false and `data` raises `recon:data:missing`.

Compressed melds: `Codec` says how the blocks are stored (`'none'`, `'gzip'`, `'bzip2'`, or an
unknown codec's name) and `Compressed` is true unless it is `'none'`. gzip melds (`comp: "gzip"`)
are read in full, the shuffle filter on float columns included. The blocks a `columns` call
needs are decompressed together by the platform's `gunzip` in one temporary-folder round trip,
so read many variables with `columns` rather than a `data` call each; small batches (and any
batch the platform cannot decompress) go through an M-code inflate instead. A block that does
not decompress raises `recon:data:corrupt`. bzip2 melds (`comp: true`): the header (names and
metadata) is readable but the data is refused with `recon:data:compressed`, since MATLAB and
Octave have no bzip2 decoder; convert them with pyrecon or tsrecon. Any other codec, and any
filter other than `shuffle`, is one no reader knows: the header opens and the data raises
`recon:data:codec` or `recon:data:filter`.

## Writing

```matlab
w = recon.WallWriter('run.wll');
t = w.addTable('run');
t.addSignal('time');
t.addSignal('x', 'Metadata', struct('units', 'm'));
t.addAlias('minus_x', 'x', 'Transform', 'inv');    % or 'aff(scale,offset)'
w.finalize();                                      % writes the header
t.addRow([0 1.5]);                                 % or a cell, or a struct by signal name
t.addRows([0.1 1.6; 0.2 1.7]);                     % a matrix: encoded at once
w.close();                                         % (readable throughout: see refresh)

m = recon.MeldWriter('run.mld');
t = m.addTable('run');
t.addSignal('time');
t.addSignal('x');
m.finalize();
t.write('time', 0:0.1:1);
t.write('x', sin(0:0.1:1));
m.close();

recon.wall2meld('run.wll', 'run2.mld');

m = recon.MeldWriter('run.mld', 'Compress', true);   % gzip blocks, floats shuffled
recon.wall2meld('run.wll', 'run3.mld', 'Compress', true, 'Shuffle', false);
```

`double` is written as float 64, integer classes as integers (`uint8` too, not as binary),
`logical` as booleans, `char` as strings, `[]` as nil. `single` is widened to float 64 unless
the signal was declared with `'Float32', true`. A meld's header is written with 9-byte
placeholders and rewritten in place at `close`, so an interrupted file reads as missing data;
`close` refuses a file with signals never written unless `'AllowMissing', true`.

`'Compress', true` (or `'gzip'`) stores every block as a gzip member, compressed by the
platform's `gzip` through a temporary folder in batches of up to 16 MiB. Float columns are
stored with the shuffle filter (their bytes split into planes, which compress better) unless
`'Shuffle', false`. `recon.wall2meld` and `recon.save` (melds only) take both options. bzip2 is
never written.

## Converting MATLAB and Simulink results

```matlab
out = sim('mymodel');
recon.save('run.mld', out);            % logsout, yout, xout, To Workspace variables
recon.save('run.wll', out.logsout);    % a Dataset; .wll writes a wall
recon.save('data.mld', 'results.mat'); % whatever the .mat file holds
recon.save('tt.mld', tt);              % timeseries, timetable, table, structs of vectors

r = recon.openMeld('run.mld');
tt = recon.toTimetable(r.table('logsout'));
ds = recon.toDataset(r);               % needs Simulink
```

In MATLAB and Octave alike:

```matlab
recon.save('run.mld', Y, 'Time', t, 'Names', {'x', 'v'});  % a matrix, a row per sample
recon.save('run.mld', struct('t', t, 'x', x, 'Y', Y));    % vectors and matrices by length
recon.save('run.wll', 'results.mat');                      % v4, v6, v7 (v7.3 needs HDF5)

[s, names] = recon.toStruct(r.table('run'));  % a field per variable (names made valid)
[Y, t, names] = recon.toMatrix(r.table('run'));
```

Signals sampled at the same times share a table, which starts with `time`. Datasets give one
table per time base (`logsout`, or `logsout_1`, `logsout_2`, ...). Signals are named by element
name (or block path and port), buses `bus.field`, vector and matrix samples `x[k]` and
`x[i,j]`. Units go in each variable's metadata as `units`, descriptions as `desc`, block paths
as `block`; the model, solver and times go in the file metadata. Integer, single and logical
data keep their types.

## Lower levels

```matlab
% msgpack, as recon stores everything
bytes = recon.msgpack.encode(struct('sigs', {{'x', 'y'}}, 'n', int64(3)));
m = recon.msgpack.decode(bytes);        % a recon.msgpack.Map, keys in file order
get(m, 'sigs')                          % {'x', 'y'}: arrays are cells
get(m, 'n')                             % int64(3): integers stay exact, uint64 above int64's range

% a column: one typed vector, decoded without a loop over the values
v = recon.msgpack.unpack_column(recon.msgpack.encode([1.5 2.5 3.5]));

% bytes from a file, memory or a URL (only the ranges asked for are fetched)
s = recon.source.from('https://example.com/results.mld');
head = read(s, 0, 18);                  % 0-based offset, length

% transforms: inv, or aff(scale, offset) meaning x*scale + offset
t = recon.transform.parse('aff(2, 1)');
recon.transform.apply(t, [1 2 3])       % [3 5 7]
```

msgpack values become MATLAB values as follows: nil `[]`, booleans `logical`, integers `int64`
(or `uint64` above `intmax('int64')`), float 32 `single`, float 64 `double`, strings `char`
(invalid UTF-8 replaced by U+FFFD), bin `uint8`, arrays 1xN cells, maps `recon.msgpack.Map`.
`ext` values are refused: recon defines none. `encode` writes them back the same way: `double`
is always float 64, `uint8` is always bin, structs and `containers.Map` are maps.

## Canonical JSON and the read/write matrix

`recon.dump(FILE)` prints a wall or meld as the canonical JSON of recon-spec's conformance
fixtures (`bytes = recon.dump(FILE)` returns it as UTF-8). Two shell scripts run it, and the
scenario writer of recon-spec's read/write matrix, in Octave (or MATLAB when `RECON_MATLAB` is
set), so recon-spec's tools can drive mrecon like the other implementations:

```sh
python ../recon-spec/tools/check.py tools/recon-dump      # every conformance fixture
tools/recon-write SCENARIO.msgpack OUT.wll                # a matrix scenario (matrix/README.md)
```

## Tests

The tests are plain function files in `tests/` that both MATLAB and Octave run.

```matlab
cd tests
run_tests()                         % MATLAB or Octave: prints each case, returns the failures
results = runtests('MreconTests')   % MATLAB: the same cases under matlab.unittest
```

CI runs them on MATLAB R2022b and the latest release (Linux, and Windows for the latest),
Octave 8 (Ubuntu 24.04's) and Octave 11, and builds and installs both packages. The URL tests
need a local server for `tests/fixtures` (copied from recon-spec), which honours Range under
`/range/` and ignores it under `/norange/`; they are skipped without it:

```sh
python tests/http_server.py tests/fixtures 8765 &
RECON_TEST_HTTP=http://127.0.0.1:8765 octave-cli --eval "cd tests; run_tests()"
```

## Releasing

`recon.version()` (`toolbox/+recon/version.m`) is the version; both packages read it.

1. On a branch: set the version in `toolbox/+recon/version.m`, and in `CHANGELOG.md` move the
   "Unreleased" entries under a `## X.Y.Z` heading. The release notes come from that section.
   Merge it into `main` once CI is green (the Release workflow's dry run runs on that PR too).
2. Tag `main` and push the tag: `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. `.github/workflows/release.yml` checks that the tag is `v` + `recon.version()` and that the
   CHANGELOG has the section, runs the whole of CI (every MATLAB and Octave test job, and both
   packages built, installed and tested), then creates the GitHub release with
   `recon-X.Y.Z.mltbx`, `recon-X.Y.Z.tar.gz` and `SHA256SUMS`. It needs no secrets: the
   workflow's own token creates the release.

Run the workflow by hand (Actions, Release, "Run workflow") for a dry run: everything but the
release, with the packages kept as the run's artifacts.

### MATLAB File Exchange

File Exchange can follow this repository's GitHub releases, so it needs setting up once, by
someone with a MathWorks account:

1. Sign in at <https://www.mathworks.com/matlabcentral/fileexchange/> and choose "Publish your
   code" (or "Upload a File").
2. Choose GitHub as the source, authorise MathWorks to read the reconformat organisation's
   public repositories if asked, and pick `reconformat/mrecon`.
3. Choose to publish from **GitHub releases** (not the default branch), so each new release
   becomes a new File Exchange version. File Exchange uses the `.mltbx` attached to the release
   when there is one, which is what users then install from the Add-On Explorer.
4. Fill in the listing: title "recon", the summary and description from
   `tools/package_toolbox.m`, the MIT licence (File Exchange reads `LICENSE`), tags such as
   simulation, results, msgpack, Simulink, and MATLAB R2022b or later on all platforms.
5. Submit. Later releases appear on File Exchange by themselves once the tag's release is
   published.

Optionally, the Octave package can be listed in the Octave Packages index
(<https://gnu-octave.github.io/packages/>) by a pull request adding a `recon` entry with the
release's tarball URL and SHA-256 to the `gnu-octave/packages` repository.

## Plan

This is phase M of the recon modernisation plan (decisions D7, D10 and D11):

- M1 scaffold: the `recon` namespace, tests for MATLAB and Octave, CI, packaging. Done.
- M2 msgpack, byte sources (file, memory, URL with Range requests) and transforms. Done.
- M3 readers: `recon.openWall`, `recon.openMeld`, `recon.open`; all recon-spec fixtures pass. Done.
- M4 writers: `recon.WallWriter`, `recon.MeldWriter`, `recon.wall2meld`. Done.
- M5 MATLAB and Simulink converters: `recon.save`, `recon.toTimetable`, `recon.toDataset`. Done.
- M6 Octave converters: matrices and `.mat` files through `recon.save`, `recon.toStruct`,
  `recon.toMatrix`. Done.
- M8 conformance and release: `recon.dump` and `tools/recon-dump`, `tools/recon-write` for
  recon-spec's read/write matrix (S3); the release workflow and 1.0.0. Done.
- M9 gzip (S4): `comp: "gzip"` read and written, the shuffle filter, unknown codecs and
  filters refused (CLARIFICATIONS.md 7). Done.

## Licence

MIT. Copyright (c) 2026 CAE Tech Limited. See [LICENSE](LICENSE).

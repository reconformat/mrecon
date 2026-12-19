# mrecon

The recon toolbox for MATLAB and GNU Octave: read and write
[recon](https://github.com/reconformat/recon-spec) simulation results (wall and meld files),
from local files or over HTTP.

One implementation in plain M-code serves both MATLAB (R2022b and later) and Octave (8 and
later), with no compiled code and no Java. Everything is in the `recon` namespace.

**Status:** in development. See [Plan](#plan) for what is done.

## Getting it

From source: clone this repository and put its `toolbox` folder on the path.

```matlab
addpath('mrecon/toolbox')
recon.version()
```

Packaged builds come from CI until the first release: the MATLAB toolbox `recon-<version>.mltbx`
(double-click it, or `matlab.addons.toolbox.installToolbox`) and the Octave package
`recon-<version>.tar.gz` (`pkg install recon-<version>.tar.gz`, then `pkg load recon`).

## Using it

The readers and writers come in M3 and M4. What is here already:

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

## Plan

This is phase M of the recon modernisation plan (decisions D7, D10 and D11):

- M1 scaffold: the `recon` namespace, tests for MATLAB and Octave, CI, packaging. Done.
- M2 msgpack, byte sources (file, memory, URL with Range requests) and transforms. Done.
- M3 readers, M4 writers and wall2meld, M5 MATLAB and Simulink converters, M6 Octave
  converters, M8 conformance and release.

## Licence

MIT. Copyright (c) 2026 CAE Tech Limited. See [LICENSE](LICENSE).

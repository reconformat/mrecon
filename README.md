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

## Tests

The tests are plain function files in `tests/` that both MATLAB and Octave run.

```matlab
cd tests
run_tests()                         % MATLAB or Octave: prints each case, returns the failures
results = runtests('MreconTests')   % MATLAB: the same cases under matlab.unittest
```

CI runs them on MATLAB R2022b and the latest release (Linux, and Windows for the latest),
Octave 8 (Ubuntu 24.04's) and Octave 11, and builds and installs both packages.

## Plan

This is phase M of the recon modernisation plan (decisions D7, D10 and D11):

- M1 scaffold: the `recon` namespace, tests for MATLAB and Octave, CI, packaging. Done.
- M2 msgpack, byte sources (file, memory, URL with Range requests) and transforms.
- M3 readers, M4 writers and wall2meld, M5 MATLAB and Simulink converters, M6 Octave
  converters, M8 conformance and release.

## Licence

MIT. Copyright (c) 2026 CAE Tech Limited. See [LICENSE](LICENSE).

# Changelog

The release workflow takes each release's notes from its section here (`## X.Y.Z`), so every
version tagged needs one.

## Unreleased

## 1.0.0

The first release: the recon toolbox for MATLAB (R2022b and later) and the `recon` package for
GNU Octave (8 and later), one implementation in plain M-code with no compiled code and no Java.
It follows recon-spec's `CLARIFICATIONS.md` and passes all of its conformance fixtures, in
MATLAB and Octave alike.

- **Readers**: `recon.openWall`, `recon.openMeld` and `recon.open`, from a path, an http(s) URL
  (with Range requests where the server honours them; a meld's blocks are fetched as asked for)
  or bytes in memory. Columns come back as `double` when every value fits, else `int64`/`uint64`,
  `logical` or cells. Transforms (`inv`, `aff`) applied; invalid ones warn and read untransformed.
  A wall still being written reads up to its last complete entry (`Truncated`, `refresh`); a meld
  variable never written reads as missing.
- **Writers**: `recon.WallWriter` (readable while it is written) and `recon.MeldWriter`, with
  aliases, transforms, metadata, float 32 signals and objects; `recon.wall2meld`.
- **gzip and the shuffle filter** (`comp: "gzip"`, `"f": "shuffle"`): read and written
  (`'Compress', true`). bzip2 melds (`comp: true`) open but their data is refused, as MATLAB and
  Octave have no bzip2 decoder. Unknown codecs and filters are refused (`recon:data:codec`,
  `recon:data:filter`) while the header still opens.
- **Converters**: `recon.save` from Simulink `SimulationOutput`, Datasets, signals, timeseries,
  timetables, tables, structs, matrices and `.mat` files (MATLAB); structs, matrices and `.mat`
  files (Octave). Back: `recon.toTimetable`, `recon.toDataset`, `recon.toStruct`, `recon.toMatrix`.
- **Lower levels**: `recon.msgpack` (`encode`, `decode`, `unpack`, `unpack_column`, `Map`),
  `recon.source` (file, memory, URL) and `recon.transform`.
- **Conformance tools**: `recon.dump` prints a file as recon-spec's canonical JSON;
  `tools/recon-dump` and `tools/recon-write` let recon-spec's `check.py` and read/write matrix
  drive mrecon.
- **Packages**: `recon-1.0.0.mltbx` (MATLAB toolbox) and `recon-1.0.0.tar.gz` (Octave package),
  attached to the GitHub release.

MIT licence, Copyright (c) 2026 CAE Tech Limited.

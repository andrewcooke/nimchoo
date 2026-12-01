# part B: fit, importer, download (status: done)

## findings (most important first)

### B1. a position at exactly 180° east passes the importer's check and crashes `nch import` in `encodePositions`

`src/nimchoo/packages/importer/extract.nim:147-171` (coordOf), `:463` (the check), `importer/series.nim:157-162` (semicircles).

The decoder reads a field with the base type the *definition* gives, so `position_long` declared `uint32` (one byte of the
definition: 0x85 -> 0x86) holding 0x80000000 is read as 2147483648 (not the uint32 marker, 0xFFFFFFFF).  Then:

```nim
lon: float(lon.get) * semicircleDegrees,          # 2147483648 * 180/2^31 = 180.0 exactly
if abs(c.lat) <= 90.0 and abs(c.lon) <= 180.0:     # kept
...
let n = round(degrees / semicircleDegrees)          # 2147483648.0
doAssert n >= -2147483648.0 and n <= 2147483647.0, "a position outside the Earth reached the arrays"
```

Scenario: a file with one record whose `position_long` is declared uint32 (or sint64) with value 2^31 -> it survives
cleaning (any series of fewer than 3 positions is kept as it is) -> `writeDecoded` -> `encodePositions` -> AssertionDefect.
With `-j` it happens in a worker thread, which ends the whole process.  The fuzzer (`tests/importer/test_fuzz.nim`) does call
`encodePositions`, but random mutation will not produce this exact value with a changed base type.  This is what is left of
the fourth review's B1: the check at the edge is in degrees, the arrays' limit is in semicircles, and the two disagree by
one value at +180.

Fix (parse at the edge, in the form the arrays hold): `coordOf` refuses, with the same warning, a latitude or longitude whose
integer is outside `int32` (and a latitude outside +-2^30), and keeps the `int32` so that nothing is converted twice; a
test with `position_long` = 2^31 declared uint32.  Confidence: confirmed (traced; 180/2^31 and its inverse are exact in
binary floating point).

### B2. `seen.flush` can leave a write transaction open; the importer hand-rolls three transactions while `Store.writing` exists

`importer/seen.nim:107-114`, `importer/importer.nim:236-326`, `importer/remove.nim:67-116`; the helper is
`db/store.nim:267-279` (`writing`).

```nim
s.beginWrite()
var done = false
let st = prepareStmt(s.db, "insert or replace into seen_file(...) values (?, ?, ?, ?, ?, ?, ?)")
try:
```

`prepareStmt` raises `StoreError` (the authorizer refuses, a schema without the table) after `begin immediate` and before
the `try`, so nothing rolls back.  `batch.flushSeen` catches the error, warns and carries on; the connection is still
inside the transaction, so the next `writeDecoded` fails at its `begin immediate` ("cannot start a transaction within a
transaction") and every later file of the run fails as `fkStore`.  Unlikely to be hit today (the statement is fixed), but
it is the class the rule "a missing abstraction is the bug" is about: `writeDecoded` and `deleteActivities` put their
prepares inside the `try`, `flush` does not, and `store.writing` (used by `user` and `tags`) would make the mistake
impossible.  Outside my part the same hand-rolled shape is in `names/countries.nim:115`, `names/features.nim:206`,
`selection/selection.nim:13`, `climbs/chosen.nim:13`, `climbs/work.nim:295, 333`.

Fix: every write transaction through `writing` (a closure that fills a captured `var` for the results), and a test that
`flush` with a refused statement leaves no transaction open.  Confidence: confirmed (the order of the lines); the trigger is
rare.

### B3. a profile with a tiny scale turns values into infinities: a Defect in the checked builds, `inf` stored in the release build

`fit/decode.nim:227, 246` (accumulated and plain integer fields), against `:114-121` (`scaled`, used for floats only);
`fit/load.nim:116-120` (`scaleCell`: refuses only 0).

```nim
fv.floats[i] = ... float(v) / sp.scale - sp.offset    # no `scaled` here
```

A profile the user gives (`nch fit --profile`, or a `Profile.xlsx` put in the cache's `system/`, which `import` then uses)
may have a scale of `1e-300`: finite and not zero, so `scaleCell` accepts it.  An integer field of a few million then
divides to `inf`.  With `--checks:on` (`nimble test`, the fuzzers) infChecks are on and this is a `FloatOverflowDefect`;
in `nimble prod` it is `inf`, which goes on into `distance_m`, the channels and the arrays (the altitude encoder drops it,
the distance does not).  The float path already guards against exactly this (`scaled`, "the same with checks on or off").
The profile fuzzer (`tests/fit/test_profilefuzz.nim`) only loads profiles; nothing decodes a file with a damaged one.

Fix: every scaled value goes through `scaled` (a value that is not finite is left out with `wkNonFiniteFloat`, as floats
are); optionally `scaleCell` refuses a scale whose magnitude is below, say, 1e-6.  Confidence: plausible (the arithmetic is
certain; that `--checks:on` includes infChecks is from the compiler's `ChecksOptions`, not run).

### B4. one damaged `distance` reading adds up to 42,949 km to a ride

`importer/extract.nim:350-361` (`distanceOf`).

```nim
for i in 1 .. distance.high:
  total += max(0.0, distance[i].v - distance[i - 1].v)
```

The sum of increases handles a counter that restarts at zero (a crash), but counts a spike in full: a record whose
`distance` (uint32, scale 100) is damaged to 0xFFFFFF00 adds 42,949,670 m, and the next record's fall is ignored.  The
positions are cleaned of exactly this kind of spike (`clean.nim`), the device's distance is not, and it is the one
preferred when present.  There is no ground truth for how often a device writes such a value; it is cheap to bound.

Fix: an increase is counted only if it is reachable in its time (`dt * fastestMps` plus a leeway, the numbers `clean.nim`
uses), else dropped with an advisory; a test with one spiked reading.  Confidence: plausible (traced; not seen in a real file).

### B5. which files need work is decided twice in `importPaths`; if the two ever differ, a pooled import waits for ever

`importer/batch.nim:152-154` and `:236-237`.

```nim
if not (c.key in table and table.getOrDefault(c.key).matches(c.size, c.mtime)):
  work.add k
...
if c.key in table and before.matches(c.size, c.mtime):
  ... continue
```

The first list is what the workers are given; the second loop takes results by index (`while k notin early:
pool.receive()`).  Equal today; a change to one (say, retrying a known failure) and not the other gives a file whose
result never comes, and `receive` blocks with no timeout.  One fact, two places, with a hang as the cost.

Fix: decide once (a `seq[bool]` or the `Seen` verdict per file, kept with the `Candidate`) and let both loops read it.
Confidence: confirmed (drift; no bug today).

### B6. the import's words and counts are written by hand in several places

* `importer/sinks.nim:279-306`: `"imported  "`, `"duplicate "`, `"unchanged "`, `"known     "`, `"failed    "`: the
  outcome words padded by hand to one width, while the same words are `LogEvent`s (`core/logfile.nim:24-27`) and the
  module's own doc says "the words are the same everywhere"; no constant, no test of the width.
* the counts of an imported file, "N activities, N stretches, N coordinates" + extras, at `sinks.nim:282-285` and again at
  `logsink.nim:124-126`; "same content as" / "already imported" at `sinks.nim:290-293` and `logsink.nim:132-135`.
* `importer/command.nim:116` and `:131`: "named N activities: ..." built twice for the screen and the log;
  `:113` `let gps = counts.gpsErrorCount` is never used (dead).
* `importer/command.nim:33` `maxDefaultJobs = 8` and the help of `-j` (`importer/params.nim:249`, "not more than 8") are
  two copies of one number; `batch.nim:362` restores `wal_autocheckpoint` to `20000`, a copy of `db/store.nim:235`.
* `importer/batch.nim:138`: `"... checking every " & "file: " & e.msg`, a literal split for no reason (and not `fmt`).

Fix: an outcome -> word table (from the `LogEvent`s) padded with the widest, with a test; one `countsText(Counts)` used by
both sinks; the constant of the jobs moved to `params.nim` and put in the help with `{maxDefaultJobs}`; `store` exports
its autocheckpoint (or a `restoreAutoCheckpoint`).  Confidence: confirmed.

### B7. `download/fetch.nim` catches `Exception`, which the rules forbid outside the top of a thread or a server loop

`download/fetch.nim:140`, `:164`: `except Exception: # (httpclient is declared to raise anything)`.

The reason is real (`httpclient`'s procs are not `raises`-annotated), but `except Exception` also catches Defects (Nim
with `--panics:off`), so a bug in `httpclient` or in our `tick` sink becomes "cannot download ...: <message>".  CLAUDE.md
lists where `except Exception` is allowed and this is not there.

Fix: say which: either add "the wrapping of `std/httpclient`" to CLAUDE.md's exceptions, or catch `CatchableError` there
(Defects then stop the program, as everywhere else), with the rule amended to allow it for undeclared third-party code.
Confidence: confirmed (rule break).

### B8. the fourth review's B9 is half done: activity ids are still `int64` across the importer's interfaces

`importer/remove.nim:28` (`planDelete(st, ids: seq[int64])`), `importer/naming.nim:61` (`pending: seq[int64]`), `:67`
(`forgetNames(ids: seq[int64])`), `:96` (`ActivityId(id)` made back from it), `importer/command.nim:39-53`
(`newestActivity: int64`, `newActivities(after: int64)`).

`Plan`, `track`, `importer.nim` and `afterImport` now use `ActivityId`/`FileId`/`UnixTime`; these do not, so their callers
(`activities/deleterun.nim:86`, `activities/command.nim:498`) can pass any `int64`.  Fix: `seq[ActivityId]` and `Option[ActivityId]`
for "the newest, if any".  Confidence: confirmed (drift).

### B9. `DownloadEvent` is a bag of fields that each belong to some kinds, with `0` and `""` for "none"

`download/fetch.nim:73-81`: `path` (deDownloaded), `bytes` (deDownloaded or deProgress), `total` "0 if not known",
`label` (deStarting), `message` (deStarting or deFailed); `download/handle.nim:143` `lastFailure: ref string`, "" meaning
none.

`ImportEvent` was made a variant in the last review (a failed file without a kind cannot be built); `DownloadEvent` is the
same kind of thing and still a bag: a `deProgress` with a `path`, or a `deFailed` with no `message`, can be made, and every
sink reads fields by convention (`sinks.nim`, `spinner.nim`).  Fix: a variant on `EventKind`, `total: Option[int64]`,
`lastFailure: Option[string]`.  Confidence: confirmed (rule break, no bug).

### B10. what `nch import --help` says about skipped failures is no longer true

`importer/command.nim:19`: "A file whose path, size and modification time are as when it was last looked at is skipped
without being read (this includes files that could not be imported)".  Since the fourth review's B3 only the failures the
file's content decides are remembered (`failure.remembered`: no activity, monitor, bad time, bad format); a file that
could not be read, a busy database or a profile that would not load are tried again.  Fix: "(this includes files whose
content could not be imported: `--slow` tries them again)".  Confidence: confirmed.

### B11. two branches that guess instead of asserting

* `fit/decode.nim:271-272`: `d.types.getOrDefault(f.typeName, (tkBase, btByte))`, "a type the profile lacks is a bug, found
  when used".  `load.loadMessages:290` already refuses such a profile, so the fallback is dead, and if it were reached it
  would decode silently as bytes, not be "found".  Use `must`.
* `importer/failure.nim:240-241`: `failureOf` maps any other `NchError` to `fkBadFormat`, which is *remembered*: an error
  kind added later (say a `TerrainError` from a step) would mark the file as bad for good.  `decodeFile` raises only the
  four kinds listed, so the branch should be `raiseAssert` (or map to a kind that is not remembered).

Confidence: confirmed.

### B12. the download handle checks "already in the cache" in two places

`download/fetch.nim:231-237` and `download/handle.nim:188-195`: the path (`sourceDir / fileFor`) and the test
(`fileExists and getFileSize > 0`, `OSError` ignored) written twice, once for `--offline`.  Fix: one
`cachedPath(dataDir, src, arg): Option[string]` used by both.  Confidence: confirmed (drift).

## the fourth review's open findings

* B1 (values from the file reach `doAssert`s): fixed, apart from the +180° edge (B1 above).
* B2 (log under `activities`), B3 (a passing failure remembered), B4 (`--profile` blamed on the file), B5 (counting), B6
  (dates in UTC): gone.
* B7 (pool state, stand-in profile, `Job`/`Prepared` bags): gone; `pool.nim` is in CLAUDE.md's list.
* B8 (sentinels): gone (`Seen`, `ImportEvent`, `jobs`, `problem`, `timestampField` and field numbers are variants or
  `Option`s); what is left is the default `failure = fkBadFormat` of `fileDoneEvent` (`events.nim:71`), harmless.
* B9 (`ActivityId`): half done, still open (B8 above).
* B10 (stale docs), B11 (the inflater sized by the caller's limit: `zipbytes.nim:95-97` now pass `e.size`): gone.

## what holds

* The tokenizer and header: every read is bounded by `dataEnd`/`fileEnd`, a chained file resets definitions and time, every
  time goes through `isFitTime` before `fitToUnix`, `timestamp_16` and compressed headers cannot leave 32 bits.
* The decoder: composites (bits <= 64, components that do not fit are skipped), dynamic fields (count from the definition,
  `take` bounded), nesting depth, developer fields of any size, NaN/inf floats left out with a warning; no `raises`.
* The profile loader refuses duplicate names and numbers, unknown types, references and values, zero and non-finite scales.
* Extraction: sessions outside 30 days, records an hour outside their session, positions off the Earth, timer segments
  and the `doAssert` in `breaksOf` (traced: a gap always has a position on each side once the empty end segments go).
* Import pipeline: one transaction per file in `writeDecoded` with prepares inside the `try`; `Job` and `Prepared` are
  variants; a worker's profile failure is `fkProfile`, not remembered; only content failures are remembered.
* `fit` and `import` declare their one mode the same way (`parseModes`, `finish`, positional doc with file completion).
* Downloads: announced and actual size checked against the source, room checked, the body checked (zip entry present and
  non-empty, gzip magic), written atomically; the inflater gets the entry's declared size.

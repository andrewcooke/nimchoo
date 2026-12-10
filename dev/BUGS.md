
# bugs

## Turning typed text into a climb

* **Bug (two readers, independently): a kept order with `climb-time:X`
  is stored as typed and found again on every read.**
  `activities/sorting.nim:66-77` (`keptActivityOrder`),
  `activities/subject.nim:23` (`pickActivities`), `subject/values.nim`
  (`resolvedKey`), `climbs/climbtime.nim:44` (`oneClimb`).  When the
  text no longer names exactly one climb (a second Farellones, a
  rename, `climbs --all --delete`, a landmark change; with `selected`,
  a climbs selection of 0 or 2+), `oneClimb` raises and everything
  that reads the selection fails (`activities` with no arguments,
  `summary`, `plot activity`).  With `selected` and a different single
  climb selected it silently sorts by that one.  `subject/sort.nim`'s
  "a rebuild cannot leave it stale" is false for this key.  Direction:
  resolve the item at `--select` and keep that, or refuse an item key
  in a kept order; at least fall back with a warning.
  
* **Bug (checked): a typed name matches as a substring**, so
  `farellones₁` also matches `farellones₁₀` to `₁₉`
  (`climbs/report.nim:45`, `climbsNamed`).
  
* Three rules answer "which climb does this text mean": `findShown`
  (exact), `climbsNamed` (substring), `oneClimb` (substring, then
  whole name), each with its own errors (`climbs/report.nim`,
  `attempts.nim:47`, `criterion.nim:22`, `climbtime.nim:44`,
  `byname.nim:12`); `typedForm` inverts `ordinalForms` by hand.  One
  resolver.
  
* A climb's name number is handled in five places
  (`segments/ordinal.nim`, `edit.nim`: `rename`, `setAuto`,
  `setFoundName`, `forgetFoundNames`; `make.nim:41`).  `rename` does
  not clear `name_was`, so forget, rename, `--auto` can give two
  climbs the same shown name.  Unnamed climbs take a number at
  creation, so subscripts grow.
  
* `ItemOf` (values of one item, `subject/values.nim:14-60, 215-293`,
  `sort.nim:23-32`) is a large mechanism with one user, `climb-time`:
  a two-value option arity, `resolvedKey`, a placeholder that asserts,
  SQL that builds a `group_concat` string parsed back into floats; two
  paths for a prefixed sort key (`valueOf`, `resolved`).  The root of
  the first bug.
  
* Small: a second `--climb-time` silently replaces the first
  (`criteria.takeRange`); `completeSortKeys` never offers
  `climb-time:`.
  

## Import: duplicates, and what a reading is

* **Duplicates are found by the file's hash only** (checked:
  `importer.nim:89`, `knownFile`).  The same ride from two sources
  (the device and an export) is two activities, counted twice in the
  selection, impulses, calendar and efforts.  A file changed in place
  is imported as a new file; `seen.nim:113` (`insert or replace` by
  path) repoints the path and the old file's activities stay,
  reachable by no path.  Direction: an overlap in time for the same
  user; refuse or replace (to decide).
  
* **Some of a file's activities deleted cannot be imported again**
  (`remove.nim:1-5`): the file and its seen row stay, so it is
  skipped, and `--slow` finds a known hash.  Against "rebuilt from the
  fit files at will".
  
* Readings are checked after they are used (`readings.nim:40-48`
  `validValues`, applied only in `series/step.nim:25`;
  `finish.nim:448` uses the distances unchecked, `clean.nim:108`
  trusts `Coord.speed`), and the limits are FIT's encodings (65.534
  m/s, uint32/100 m, FIT's altitude offset), not meanings.
  
* Left from the neutral ride: FIT's errors pass through the importer
  (`importer.nim:76`, `readers.nim:19,87`, `failure.nim:33-38`:
  `FitError | ProfileError | XlsxError`, `ImportOptions.profile` a FIT
  `Profile`); the speed carried twice (`Coord.speed` and `rdSpeed`)
  and `Coord` meaning a raw fix and a stored position
  (`ride/coord.nim:9`, `fit/activity.nim:94`); `describe.nim:34` tests
  FIT's `"generic"`, `ActivityInfo.sport` uses "" for none, and the
  importer's package doc describes a line and headings that are not
  what `activityLine` writes.
  
* The riding can lie outside the activity's start and end
  (`finish.nim:96-125` `cover`, `sessionSlackS`); with every timer
  event before the session, positions outside it are dropped.  No
  stated invariant.
  
* `batch.importPaths` (`batch.nim:112-357`) is one 250-line proc with
  the outcome in loose locals, described again in six near-identical
  branches of `events.nim:63-132`.  Direction: a variant
  `FileOutcome`, from which the seen row and the event are made.
  
* A step gets only a `DbConn`, so `series` prepares its insert up to 8
  times per activity (`steps.nim:33`, `series/step.nim:31`);
  `stored.readArrays` reads one row with two queries.
  
* The checkpointer thread is not stopped if the import raises
  (`batch.nim:207-214, 340-345`: no `finally`).

* Small: `remove.nim` counts forgotten files twice; `Session` copies
  `db` and `path` beside `store`; `nch import`'s help describes what
  its contributors do.
  
## The readings as believed

* Three cleaning algorithms in three packages, applied unevenly: heart
  rate (`ff/calc.nim` `cleaned`), speed
  (`activities/activityvalues.nim:98` `withoutSpikes`), cadence
  (`activities/cadence.nim` `undoubled`, for drawing only).  The
  values use the cleaned readings; the plot draws heart rate and speed
  raw.  Two "far from the local median" routines with their own
  constants.  Direction: one place per reading (`readings` or
  `series`) for the readings as believed, used by the values and the
  plot.

## One meaning for each value

* **A ride's impulse has three definitions**: the value (listing,
  `--sort impulse`) applies the model's tags
  (`ff/heartvalues.nim:69-82`, `countsSql`); the plot frame and
  calendar shade ignore them (`ff/selectedimpulse.nim:21-37`); the
  summary applies them per model (`ff/impulses.nim:126`).  A model of
  `sport:running*` puts cycling rides in the plot's bars and `-` in
  the listing.
  
* The summary's `ride` section works out speed in Nim and formats it
  itself (`activities/summarysection.nim:20-60`) instead of reading
  the `Value`s.
  
* The heart-rate values and zones use `defaultModel().maxGapS`, the
  compiled constant, not the stored or a selected model
  (`ff/heartvalues.nim:20`, `zonesection.nim:82`); `nch ff --add NAME`
  without `--base` copies the compiled values, not the stored
  `default` (`ff/command.nim:88`).
  
* Totals add only the rows that have a figure and do not say so
  (`activities/table.nim:177`, `footerDetail`): `ascent` offline,
  impulses the model does not count.
  
* The values speed, max-speed, heart-rate, max-heart-rate and
  impulse are tested only by name
  (`tests/registry/subject/test_values.nim:139`); no test filters or
  sorts by them on a database.
  
* `active`'s help says "while the timer ran"; it is the riding less
  the pauses (`importer/active.nim`).

* `zoneNote` (`activities/command.nim:302`) counts before
  `--first`/`--last`.  `readRows` (`rows.nim:93`) runs the ordered
  query once per column (cheap only because the functions remember).

## Upkeep: what reads stored work asks for it

* `needs` exists on `Value`, `CalendarShade`, `PlotFrame` and
  `SummarySection` only; map frames, calendar frames, `Criterion` and
  the efforts section have none, so `activities --climbs X`, `calendar
  climbs`, the map's climbs, gates and efforts and the summary's
  efforts show stale work silently (`map/command.nim:80` passes a
  `prepare` returning `@[]`).  `names/package.nim` says "do not build
  lazy back-filling", against upkeep's premise.
  
* The tasks are worked out from what was typed
  (`activities/request.nim:283` `valuesUsed`), not from what is read
  (a kept order, a `shown` value from another package).
  
* One terrain tile that never comes stops climbs and efforts for that
  ride and every later one, for good (`climbs/work.nim:238-258`,
  `altitude/fill.nim:40-52`), efforts on known climbs too.  The
  "order-independent catalogue" holds only for a full rebuild.
  
* A ride's time zone is set as a side effect of naming
  (`names/naming.nim:140-170`, `importer/named.nim:12`: `name is null`
  marks both); naming.nim's doc names `imported.nim`, which is gone.
  
* A landmark's change and the forgetting of the names made from it are
  separate transactions (`names/landmarks.nim:56-81, 98-122,
  132-137`).

## The selection's steps, written twice

* `subject/steps.nim` says the steps are written once, but it holds only the options, help and numbering; the steps are
  coded in `activities` (`matchSql`, `command.nim:330,414,442`) and
  again in `climbs` (`found.nim:88-215`): `--within`, `--invert`,
  `latest` before the invert, `--also`, the place-name retries.
  
* `ListState.criteriaGiven` is set by hand in nine option bodies
  (`activities/criteria.nim`); the grammar knows whether `CRITERIA`
  was given, but `parseModes` hands `finish` only the mode's index
  (`args.nim:600-630`).

* The criteria pipeline: `ListState`, `Collected`, `Filter`, `Env`,
  `Resolved`, `Search`; `request.Place` re-encodes `near.Spot`; the
  order resolved twice (`resolveScope`, `listActivities`).
  
* `latest`/`previous` read into two enums (`ui/ranges.nim:234`
  `Referent`, `near/near.nim` `SpotKind`).

* `near` (a library) holds activity rules and the words of
  `names/places`' ranking (`settle`, `placesStep`).

## Climbs and segments

* The split of `segments` from `climbs` is mostly in name: `segments/kinds` has one
  contributor; segments' docs talk about climbs (`display.nim:1`,
  `ordinal.nim`); `nch climbs` drives the segment features;
  `segments/mapframes.nim:20` calls each kind's whole `describe` to
  take one cell as the name.  Fold back until a second kind, or move
  name, number, retiring and the resolver fully into segments.
  
* `climbs/summarysection.nim` (91 lines) is dead, kept "in case", and
  keeps `summary` in climbs' `depends`.

* Small: `names/rides` is built to combine several contributors and
  has one; `shownName(st, id)` loads every segment; the fragment
  comments in `segments/package.nim:44-48` are on the wrong file.
  
## The views

* The four views' point types repeat `subject`, `name`, `summary`,
  `shown`, `readsSelection`, `tables`, `needs` and have drifted
  (`map/frames.nim:43-59`, `plot/frames.nim:96-120`,
  `calendar/frames.nim:30-75`, `summary/sections.nim`).

* The `tables` field of frames and shades is read by nothing but tests
  (checked); `ff/impulses.nim:171` keeps lists only to fill it;
  `SegmentKind.tables` exists for it.

* The plot knows rides: `axActivity` with `ActivityId`, `along`,
  `several`, `RuleStyle`, `deviceSeries`, `recordedOpacity`,
  `--activity N`, `Subject.gaps`, each with one contributor
  (`plot/frames.nim:58-120`, `plot/command.nim:131-198`); hex colours
  in `activities/activityframes.nim:194-204` and the page's palette.
  An id in the page's addresses and cache file names
  (`plot/params.nim:88`, `plot/command.nim:137`).
  
* The summary's sections write tables as styled markup and
  `summary/blocks.nim:52-177` parses them back (rows, cell breaks,
  ranks from `em`/`hide`, number columns guessed by parsing text).
  Four sections use it.
  
* The plot fetches one frame of one ride per request, each a full
  `nch` worker (exec, SpatiaLite, schema check, upkeep; four at a
  time, the rest polling at 20 ms): 10 rides by 6 frames is 60
  processes (`plot/page.html:66-76`, `web/workers.nim:27-31`).  Not
  measured.
  
* The worker answers through its human-readable output (first line a
  path, the rest warnings) and a file in the cache, which the server
  reads inside its one async loop (`web/handler.nim:125-152`,
  `web/view.nim:120-137`).

## The cache, the templates, the web server

* **Bug: `nch cache --delete system` (or `all`) deletes the author's
  own files** (checked: `cache/files.nim:44, 117`): edited templates
  and themes, the author's own themes, a replaced `Profile.xlsx`; the
  help says "unpacked again".  `~/.cache/nch/system/themes/dark.theme`
  differs from its manifest here.
  
* An edited template overrides the built-in one for good, silently,
  though the pages read the JSON the code makes
  (`bundle/unpack.nim:120-135`, `plot/page.nim:57-70`); files the
  program no longer carries stay (`system/templates/ff.html`).
  
* The server (low, one user on a VM): the token file is created before
  its mode is set (`web/token.nim:52-58`); the cookie goes to every
  port on localhost (`handler.nim:203`); the CSP allows inline scripts
  and all of unpkg.com (`libraries.nim:62-66`); the token on
  `xdg-open`'s command line (`launch.nim:96`); branches for a server
  from an older `nch` (`launch.nim:154-160, 241-247`, against "nothing
  kept for compatibility").
  
## Commands and core

* The same `case parsed.kind of pkHelp/pkProblem/pkUnit/pkOk` block in
  16 commands (checked), the command's name typed as a string about 45
  times beside its `commandName`; `CommandDecl`'s parts tied by
  convention (`core/manifest.nim:20-40`).  One constructor.
  
* `core/` holds about 4,000 lines that are not below every package:
  the command line (`modes` 817, `complete`, `unitfix`, `ask`,
  `keys`), the `nch packages` view (`inventory` 543, `wrap`), a table
  library (`ruled`, used by 16 package files), the theme language, and
  package errors (`FitError`, `ProfileError`, `XlsxError`, `ZipError`,
  `TemplateError`, `TerrainError`, `ImportFailure`), so a package with
  a failure of its own edits core.
  
* `db`'s own fragment is added by hand in four places
  (`db/package.nim:30` `fragments: @[]`, `store.nim:27,164,345`,
  `registry.nim`: `schema`, `newAllAccess`); the cross-package foreign-key check never
  sees db's tables.
  
* `AccessMode`: `amOff` is never made; "off" is a nil `Access`
  (`core/access.nim:15-18`, `db/access.nim:109,122-132`);
  `settings.nim:192` reads `g.access.mode` without a nil check.
  Package "" is never checked.
  
* The cascade exemption (`core/access.nim:114-117`) covers any action,
  not only cascaded writes, and `written` gathers over a whole
  fragment script (`db/access.nim:69-71`): a fragment could alter
  another package's table that refers to its own.

* **`fragment` and SpatiaLite's tables have no owner**, so any package
  may write them (`core/access.nim:111-113`: no owner, allowed): no
  fragment makes them (`fragment` is made by `store.bringUpToDate`,
  SpatiaLite's by a function), so ownership never sees them.  They
  should be `db`'s, as `sharedOwner` means.
  
* `g.say` is used by nothing; `nch fit` writes `stdout.write
  g.inTheme(...)` (`fit/command.nim:141`), which the guard test does
  not catch.
  
* The parser (`args.nim`, `usage.nim`, `core/modes.nim`: about 1,850
  lines for 19 commands): forms expanded as a product, a search for
  the fewest options to add, the grammar rebuilt on every parse,
  request and completion; about 200 lines phrase messages
  (`args.nim:449-640`).  `parseOptions*` exported for tests.
  
* Hand-kept copies: `builtinCommands` and `allCommands`; the head
  synopsis written by hand (`head.nim:96`, missing
  `--install-completion`, `--version`, `--config`); `inventory.nim:96`
  building an `Access` itself; `isOption` and `isOptionWord`;
  line-drawing detection twice; `programStyles = baseStyles`.
  
* Number reading written four times (`units.unitNumber`,
  `ranges.numberEnd`, `ranges.parseTol`, `parseTimeSpan`).

* Packages too small to be packages: `childasync` (one user),
  `hashing`, `lookup`, `atomic`, `version`, `fold`.  `editable`'s
  `NoSteps` is used by tests only, its doc names `users`, and
  `sayList` returns a plain string.
  
* Small: `introspect.nim:200-204` puts a joined list in `~"..."`;
  `settings.nim:184` backticks in plain text; docs point at
  `ui/style.render()`, which does not exist; `modes.nim:584` `discard
  least`; `keys.nim` leaves the tail of longer escape sequences as
  stray keys.

## Themes

* `core/theme.nim` (991 lines) carries an expression language
  (references, HSV, `{...}`, arithmetic, overflow guards, `:428-820`)
  used by three lines of `dark.theme`, all `v=v^k`; its one caller is
  `themes/choose.nim`.  The drawing rebuilds the scales on every span
  and copies the theme on every `show` (not measured).
  
* Table lines use `theme.given(lineStyle)`, an exact lookup, so
  `alt+hide` is ignored for lines (`theme.nim:977`, `globals.nim:79`),
  against "rules that nest".

## The repository and the tests

* Three compiled binaries are committed under `src/` (checked):
  `importer/paths`, `tags/found`, `tags/params` (from commit
  10f2b39c).  Stray test binaries in `tests/core/`; empty
  `tests/activity/channels/`, `tests/commands/activitiescmd/`.

* No CI runs the tests (`.github/workflows/` has only `docs.yml`), and
  they need `../choochoo/data`.

* The guard tests each scan the source with a lexer of their own
  (`test_backticks.nim:17`, `test_spans.nim:8`, `test_rules.nim:45`,
  `test_fmt.nim:12`, `support/importgraph.nim`), with different blind
  spots (`fmt"""..."""`, raw strings), all failing open.  One
  tokeniser in `support/sources`.
  
* Untested: `web/launch.nim` (260 lines), `climbs/segmentkind.nim`,
  `activities/landmarkrides.nim`, `ff/plotframes.nim`.

* Stale: the comments in old schema fragments
  (`importer/001-schema.sql`, `series/001-schema.sql:5`,
  `ff/001-schema.sql:49`), frozen by "never edit a fragment";
  `profiling/package.nim:4` on module-level state; `user.Zones` and
  `zoneinfo.Zones`, two types with one name.
  
* FTHR and the heart-rate zones are `ff`'s, but stored and parsed in
  `user` (`user/profile.nim`, `zones.nim`).

## Loose ends

* **Names checked as strings, then parsed again with `.get`**:
  `editable.Action.names` (`editable.nim:63`) should hold parsed
  values; `ff/command.nim:55`, `tags/params.nim:163`,
  `tags/command.nim:147`.

* **A frame's `summary` is a string, not a `Line`**
  (`map/frames.nim:46`, `calendar/frames.nim:37,43,63`), so its
  backticks show as they are.  Also check on a terminal that the
  strings built for the log or `ImportReport.text`
  (`importer/failure`, ...) show no backtick that should be a style.

* **Small**: `head.nim:174` names the `log` command in the dispatcher
  (a `logged` field on `CommandDecl`); `settings.nim:171` prints
  backticks as they are; `core/complete.nim:146`, the `grammar.isNone`
  branch, cannot happen.

* **Triggers are not checked by the access model** (the authorizer
  skips statements inside a trigger, `db/access.nim:66-67`).  The
  three today (`ff/001-schema.sql:44,66`,
  `segments/001-schema.sql:54`) write their own package's tables;
  nothing checks the next one.



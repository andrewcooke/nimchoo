
# bugs

Each bug has a priority, and the bugs of a section are in its order,
the sections by their most urgent bug:

* **P1**: a person sees wrong results, a failing command, or lost or
  doubled data, in ordinary use.
* **P2**: wrong only in a less likely case, or a missing check that
  will let the next mistake through.
* **P3**: structure, duplication or cleanliness; nothing a person
  sees, or only cosmetically.

Paths are from `src/nimchoo/pkg/<pgkind>/` (`climbs/report.nim`), or
from `src/nimchoo/` (`core/`, `head.nim`).

## Turning typed text into a climb

* **P2. Three rules answer "which climb does this text mean"**:
  `findShown` (exact, `climbs/byname.nim:11`), `climbsNamed`
  (substring, `climbs/report.nim:30`), `oneClimb` (substring, then
  whole name, `climbtime.nim:44`), each with its own errors (also
  `attempts.nim:47`, `criterion.nim:22`); `typedForm`
  (`climbtime.nim:19`) inverts `ordinalForms` (`sectors/display.nim`)
  by hand.  Where a number typed matched the start of a longer one,
  one rule was fixed (`holdsTyped`) and `oneClimb`'s fallback is
  still its own.  One resolver.
  
* **P2. A climb's name number is handled in five places**
  (`sectors/ordinal.nim`, the fold/trim SQL four times;
  `sectors/edit.nim`: `rename`, `setAuto`, `setFoundName`,
  `forgetFoundNames`; `sectors/make.nim:39`).  `rename` does not
  clear `name_was`, so a forget, a rename and `--auto` can give two
  climbs the same shown name (rare).  Unnamed climbs take a number at
  creation, wasted once they are named, so their subscripts grow.
  
* **P2. Small**: a second `--climb-time` silently replaces the first
  (`activities/criteria.nim:188`, `takeRange`; the help does not say
  so); `completeSortKeys` (`activities/completion.nim:29`) never
  offers `climb-time:`.
  
* **P3. `ItemOf`** (values of one item: `subject/values.nim:35-46,
  207-293`, `sort.nim:23-32`) is a large mechanism with one user,
  `climb-time`: a two-value option arity, `resolvedKey`, a placeholder
  that asserts (`unresolvedItem`, :86), SQL that builds a
  `group_concat` string parsed back into floats (:240-243); two paths
  for a prefixed sort key (`valueOf`, `resolved`).  The root of the
  kept-order bug.

## One meaning for each value

* **P2. `zoneNote` counts before `--first`/`--last`**
  (`activities/command.nim:316`, its `matchSql` at :330-332 has no
  limit), so its warning can count activities the limit drops.
  `readRows` (`activities/rows.nim:83-87`) runs the ordered query once
  per column (cheap only because the functions remember; not
  measured).
  
* **P2. The values speed, max-speed, heart-rate, max-heart-rate and
  impulse are tested only by name**
  (`tests/registry/subject/test_values.nim:139`): their helpers are
  tested, their SQL is not; no test filters or sorts by them on a
  database.
  
* **P3. The summary's `ride` section works out speed in Nim and
  formats it itself** (`activities/summarysection.nim:23-36`) instead
  of reading the `Value`s; the same formula today, and no `Value` for
  the speed over the elapsed time it also shows.

* **P3. An activity's `start_place` and `name` say two things with
  one column**: null is "not named yet" (the next import names it)
  and '' is "looked at, nothing to say" (`importer/001-schema.sql`,
  `importer/named.writeName`), so every reader writes `nullif(...,
  '')` (`activities/rows.nim:31`, `activities/subject.nim:25`) and
  the rule against "" for none is broken.  Direction: naming records
  what it has done in a table of its own (as `climbs_done`), and the
  two columns are `Option`s, null for nothing to say.

## Import: duplicates, and what a reading is

* **P2. Some of a file's activities deleted cannot be imported again**
  (`importer/remove.nim:1-5`, as designed): the file and its seen row
  stay, so it is skipped, and `--slow` finds a known hash.  Against
  "rebuilt from the FIT files at will".  Needs a file of several
  activities (multisport, or a break over 12 h).
  
* **P2. Readings are checked after they are used**
  (`readings/readings.nim:37-48` `validValues`, applied in
  `series/step.nim:25` and to the distance in
  `ride/finish.runningDistance`; `ride/clean.nim:108` trusts
  `Coord.speed`), and the limits
  are FIT's encodings (65.534 m/s, uint32/100 m, FIT's altitude
  offset), not meanings.  Unlikely to show: the decoder drops FIT's
  invalid values.
  
* **P2. The riding can start before the activity**: `cover`
  (`ride/finish.nim:92-125`) can extend a timer segment up to
  `sessionSlackS` (an hour) outside the session.  And with every timer
  event before the session, the riding becomes the session and
  positions outside it are kept, against the stated invariant "every
  position lies in the riding" (`finish.nim:17`).  No stated relation
  between the riding and the start and end.  Damaged timestamps only.
  
* **P3. Left from the neutral ride**: FIT's errors pass through the
  importer (`importer/importer.nim:76`, `readers.nim:19,90`,
  `failure.nim:36-41`: `FitError | ProfileError | XlsxError`;
  `ImportOptions.profile` gives a FIT `Profile`, `batch.nim:20`); the
  speed carried twice (`Coord.speed` and `rdSpeed`) and `Coord`
  meaning a raw fix and a stored position (`ride/coord.nim:9`,
  `fit/activity.nim:95`); `importer/describe.nim:34` tests FIT's
  `"generic"`, `ActivityInfo.sport` uses "" for none (:21); the
  importer's package doc describes a line and headings that are not
  what `activityLine` and `activityHeadings` write.
  
* **P3. `batch.importPaths` (`importer/batch.nim:103-357`) is one
  250-line proc** with the outcome in loose locals, described again in
  six near-identical branches of `events.nim:64-133` (`fileDoneEvent`).
  Direction: a variant `FileOutcome`, from which the seen row and the
  event are made.
  
* **P3. A step gets only a `DbConn`**, so `series` prepares its insert
  once per reading, up to 8 times per activity
  (`importer/steps.nim:33`, `series/step.nim:31-44`);
  `series/stored.nim` `readArrays` (:27-50) reads one row with two
  queries.  Not measured.
  
* **P3. Small**: `importer/remove.nim` adds up `files` in its loop
  (:84-90) and then overwrites it (:108); `Session` copies `db` and
  `path` beside `store` (`user/session.nim:21-23`); `nch import`'s help
  (`importer/command.nim:18`) describes what its contributors do.

## The cache, the templates, the web server

* **P2. An edited template overrides the built-in one for good,
  silently** (`cache/unpack.nim:126-128`, `faCustom`), though the
  pages read the JSON the code makes (`plot/page.nim:57-85`): a change
  to that JSON breaks an edited page without a word (only themes and
  the FIT profile say they are the author's).  Files the program no
  longer carries stay (`system/templates/ff.html`).
  
* **P2. The server** (one user on a VM, so low): the token file is
  created before its mode is set (`web/token.nim:55-57`); the cookie
  goes to every port on localhost (`web/handler.nim:164`); the CSP
  allows inline scripts and all of unpkg.com (`web/libraries.nim:61-67`;
  the library tags carry SRI hashes); the token is on `xdg-open`'s
  command line (`web/launch.nim:91`); branches for a server from an
  older `nch` (`launch.nim:150-155, 246-251`), against "nothing kept
  for compatibility".

## Upkeep: what reads stored work asks for it

* **P2. Retiring an activity runs no upkeep**: `nch activities
  --retire` (`activities/command.nim:566`) runs the tasks only when
  showing activities again, so a retired ride still counts in the
  segments (chosen from all the rides that are not retired) until the
  next import or `--unretire`.  Retiring should run the tasks as
  showing again does.

* **P2. `needs` exists on `Value`, `CalendarShade`, `PlotFrame` and
  `SummarySection` only**: map frames, calendar frames, `Criterion`
  and the efforts section (`sectors/summarysection.nim:106-113`) have
  none, so after an import that could not fetch a tile or a name,
  `activities --climbs X`, `calendar climbs`, the map's climbs, gates
  and efforts and the summary's efforts show old work, without a word,
  until the next import or `nch climbs` (`map/command.nim:80` passes a
  `prepare` returning `@[]`).
  
* **P2. A value in a ride's summary cannot have `needs`**: the ride
  section shows the values that say `inRide`
  (`activities/summarysection.nim`, `figuresOf`), but a section's
  `needs` is fixed when it is declared, so a task-backed value marked
  `inRide` would be read before its task ran (a ride just imported
  with no place, totals without it).  None has `needs` today, and
  `tests/activity/activities/test_summarysection.nim` refuses one.
  Fix: a section's `needs` made from the extensions, or the summary
  collecting the `needs` of the `inRide` values.

* **P2. The tasks are worked out from what was typed**
  (`activities/request.nim:272-285`, `valuesUsed`), not from what is
  read: a `shown` value of another package would be missed (none has
  `needs` today).
  
* **P2. One terrain tile that never comes stops climbs and efforts for
  that ride and every later one, for good**
  (`climbs/work.nim:236-266`, the stop at :252-257;
  `altitude/fill.nim:40-42`), efforts on known climbs too, though
  `work.nim:10-11` says those still come.  A warning says the climbs
  wait (`climbs/kept.nim:33-37`).  Needs a tile that is never readable:
  rare, but nothing recovers.
  
* **P2. Downloads fail if `nch` is rebuilt while it runs**
  (`download/fetch.nim:206`, `inflateInChild(getAppFilename())`):
  inflating runs the program's own file as a child, and a file
  replaced meanwhile is "(deleted)", so every download of the run
  fails ("cannot run /home/andrew/nimchoo/nch (deleted)") and the
  terrain waits.  Seen with `~/reboot.sh` run twice at once.

* **P3. A ride's time zone is set as a side effect of naming**
  (`names/naming.nim:130-171`, `importer/named.nim:12-30`: `name is
  null` marks both), so a ride that cannot be named (offline) has no
  zone from its place either; `naming.nim:3` names `imported.nim` and
  `importer/after`, which it no longer is.

## The selection's steps, written twice

* **P2. The steps are coded twice**, though `subject/steps.nim:1-5`
  says they are written once (it holds only the options, help and
  numbering): in `activities` (`matchSql`, `command.nim:278, 307, 330,
  414, 442`) and again in `climbs` (`found.nim:88-212`): `--within`,
  `--invert`, `latest` before the invert, `--also`, the place-name
  retries.  They have drifted: activities' place-name trial applies
  `latest` (`command.nim:296-307`), climbs' does not
  (`found.nim:165-178`); and the shared help `near.eachPlaceStep` says
  "in the order given", while both do `--from` then `--near`
  (`criteria.nim:405-410`, `found.nim:156`).
  
* **P2. `ListState.criteriaGiven` is set by hand in nine option
  bodies** (`activities/criteria.nim`, read at :431): a new criterion
  that forgets it acts on the selection instead of searching.  The
  grammar knows whether `CRITERIA` was given, but `parseModes` hands
  `finish` only the mode (`args/args.nim:627`).
  
* **P3. The criteria pipeline**: `ListState`, `Collected`
  (`criteria.nim`), `Filter`, `Resolved` (`request.nim`), `Env`,
  `Search` (`command.nim:161,168`); `request.Place` (:37) re-encodes
  `near.Spot` (`criteria.placeOf`, :372-387); the order resolved twice
  (`resolveScope`, `listActivities`: `command.nim:396-399, 436-437`).
  `latest`/`previous` are read into two enums (`ui/ranges.nim:17`
  `Referent`, `near/near.nim:26` `SpotKind`).
  
* **P3. `near` (a library) holds activity rules and the words of
  `names/places`' ranking** (`near/near.nim:130` `settle`, :185
  `placesStep`, the help at :142-147).

## The access model

* **P2. Triggers are not checked, and should probably not be
  allowed** (the authorizer skips statements inside a trigger,
  `db/access.nim:66-67`).  There are nine today: four in `ff` on
  `user`'s tables (`ff/001-schema.sql:60-77`), two in `climbs`
  (`climbs/001-schema.sql:29,36`), two in `sectors`
  (`sectors/001-schema.sql:58,76`) and one in `selection`
  (`selection/001-schema.sql:16`).  Six fire on another package's
  table (`user_profile`, `user_zone`, `activity_all`, `sector`), so
  the work a change causes is hidden in the schema of a package above
  it, out of sight of the code and of `nch packages`.  SpatiaLite's
  spatial-index triggers are the exception.  Look at each one: what it
  does as code (an extension point such as `upkeep/tasks`, or a
  delete by cascade), and whether a check that refuses `create
  trigger` in a fragment (apart from SpatiaLite's) is worth having.
  
* **P2. The cascade exemption** (`core/access.nim:113-116`) covers any
  action, not only cascaded writes, and `written` gathers over a whole
  script (`db/access.nim:78-81`, reset only by `enter`, which a
  fragment's script calls once): a fragment could alter another
  package's table that refers to its own.
  
* **P2. `fragment` and SpatiaLite's tables have no owner**, so any
  package may write them (`core/access.nim:110-112`): no fragment
  makes them (`fragment` is made by `db/store.nim` `bringUpToDate`,
  SpatiaLite's by a function), so ownership never sees them.  They
  should be `db`'s, as `sharedOwner` means.
  
* **P3. `db`'s own fragment is added by hand in four places**
  (`db/package.nim:31` `fragments: @[]`, `db/store.nim:27,164,345`,
  `registry.nim`: `schema`, `newAllAccess`); the cross-package
  foreign-key check (`core/registry.nim:160-191`) never sees db's
  tables (it makes none by DDL today).
  
* **P3. `AccessMode`: `amOff` is never made**; "off" is a nil `Access`
  (`core/access.nim:16-18`, `db/access.nim:100,109`); `settings.nim:192`
  reads `g.access.mode` without a nil check (only a test could reach
  it).  The SQL of package "" (`core`, `head.nim`, `settings.nim`, the
  tests) is never checked.

## The repository and the tests

* **P2. The guard tests each scan the source with a lexer of their
  own** (`tests/core/test_backticks.nim:17`, `test_spans.nim:9`,
  `test_rules.nim:45`, `test_fmt.nim:14-23`,
  `tests/support/importgraph.nim:16`), with different blind spots, all
  failing open: `test_fmt` and `idsShown` never see `fmt"""..."""`,
  `test_spans` takes `\` as an escape in raw strings, `importgraph`
  strips from a `#` inside a string.  One tokeniser in
  `support/sources`.
  
* **P2. `web/launch.nim` (260 lines) is untested**: nothing calls
  `serveWeb` or `stopWeb`, which every `map` and `plot` uses.
  
* **P3. The tests leave their folders in the temporary directory**:
  about a hundred fixed names under `getTempDir()`
  (`nch-test-rides`, `nch-test-bests`, `nch-test-climbs-work`, ...;
  `tests/support/rideworld.nim:15`, `bestsdata.nim:13` and others),
  each removed at its start but not at its end.  In shards they are
  under `nch-test-shard-N`, which `tools/testrun.nim:163` clears at the
  start of the next run but keeps for its `output.txt`, data and all;
  a test file run alone leaves them in `/tmp` itself.  On 2026-12-17
  they held about 1 GB, and `/tmp` is in memory (tmpfs), so they
  filled the swap.  Each test's folder removed when it ends; a shard
  keeps only its output.
  
* **P3. `nimble unused` spends most of its time idle**
  (`tools/unused.nim`): on 2026-12-13 it took several minutes, its
  `nimsuggest` processes at about 12% CPU each (15 s of CPU in 2
  minutes) while their output still grew, so each query waits on
  something (`nimsuggest` itself, or how `build/unused` feeds it on
  stdin) rather than computing.  Not yet looked into.
  
* **P3. No CI runs the tests** (`.github/workflows/` has only
  `docs.yml`), and they need `../choochoo/data`.
  
* **P3. Three compiled binaries are committed**:
  `importer/paths`, `tags/found`, `tags/params` (about 100 KB each,
  from commit 10f2b39c).
  
* **P3. Stale**: comments in schema fragments, frozen until the next
  squash: `importer/001-schema.sql` (names `importer/extract.nim` and
  `importer/stretch.nim`), `series/001-schema.sql:5`,
  `ff/001-schema.sql:49`, and `dev/segments.md` (deleted) in
  `climbs/001-schema.sql` and `sectors/001-schema.sql`;
  `profiling/package.nim:4` says profiling holds the only module-level
  state but the checkpointer's (`test_rules.nim` lists four);
  `user.Zones` and `zoneinfo.Zones`, two types with one name.
  
* **P3. FTHR and the heart-rate zones are `ff`'s, but stored and
  parsed in `user`** (`user/profile.nim`, `user/zones.nim`), so `ff`
  has a trigger on `user_profile` (`ff/001-schema.sql:66`).

## Text that shows its backticks

* **P3. Small**: `settings.nim:171` (`"yes (`--offline`)"`, plain) in
  `nch --config` offline; `introspect.nim:203-211` (`unknown`) puts
  joined lists of names into `~"..."` for a mistyped package or point;
  `editable.sayList` (`editable.nim:381`) returns a plain string, so
  model and landmark names in the delete prompts are not shown as
  typed names.

## Climbs, segments and sectors

* **P2. A damaged route is reported with an id, as a climb**:
  `sectors/overlap.nim:109` raises `damagedRoute("sector " & $id)`,
  which shows an internal id (no ids are ever shown).  The message
  (`sectors/routes.nim:11-13`) also calls every sector a climb and
  says to run `nch climbs --all --delete`, which does not touch a
  damaged segment.  It should name the sector as it is shown (its
  name, or its kind) and give the cure of its kind.

* **P3. The places spend a quarter of their time finding the sport**:
  `topSportSql` (`tags/sport.nim`) is a subquery over the tags for
  every figure compared (`ranks/ranks.nim`, `standings` and
  `totals`).  With the sport comparison removed, the summary of 150
  rides took 5.35 s against 7.27 s (13 ms of 48 ms a ride).  Find the
  ride's sport once and keep the rides with a `sport:` tag of the same
  first part, through the tags index (with two sport tags a ride would
  then compete in both).  Only if the summary feels slow.

* **P3. The places' callers query again for what a standing drops**:
  `bests/summarysection.nim` reads the offset of each best into a
  table keyed by target, and `sectors/summarysection.nim` matches
  each sector's description to its standings in a nested loop,
  because `Standing` carries only the group, when and the figure.
  Small (one query a ride); the alternative, `ranks` handing back SQL
  for each caller to join, would make every caller parse the places.

* **P3. A kind of sector gives its order twice**: in its `natural`
  field (`("c.gain_m", true)`, which `kinds.naturalSql` makes the
  `order by` of the listings) and again in the SQL of its `describe`
  (`order by c.gain_m desc, s.id`, `climbs/sectorkind.nim`; the same
  in `segments/sectorkind.nim`).  Change one and the efforts in the
  summary are no longer in the listing's order.  `describe` ordered by
  `naturalSql` of its kind.

* **P3. The split of `sectors` from `climbs` is mostly in name**:
  `sectors/kinds` had one contributor (`climbs/sectorkind.nim`; now `segments` too);
  sectors' docs talk about climbs (`sectors/display.nim:1`,
  `ordinal.nim:1`); `nch climbs` drives the sector features;
  `sectors/mapframes.nim:20-26` (`kinded`) calls each kind's whole
  `describe` (every sector's name, the selection, every cell) to keep
  one cell as the name.  Fold back until a second kind, or move name,
  number, retiring and the resolver fully into sectors.
  
* **P3. Small**: `names/rides` (`names/rides.nim:32-54`) is built to
  combine several contributors and has one
  (`activities/landmarkrides.nim`); `shownName`
  (`climbs/byname.nim:39-41`) loads every sector; the fragment
  comments in `sectors/package.nim:37-39` are on the wrong file.

## The views

* **P3. The plot knows rides**: `axActivity` with `ActivityId`,
  `LineStyle`, `deviceSeries`, `recordedOpacity` (two ride packages
  contribute: `activities`, `altitude`), and `along`, `several`,
  `RuleStyle`, `--activity N`, `Subject.gaps` (`activities` alone)
  (`plot/frames.nim:57-119`, `plot/command.nim:131-198`); hex colours
  in `activities/activityframes.nim:194-202` and the page's palette
  (`plot/page.html:56`).  An id is in the page's addresses and the
  cache's file names (`plot/params.nim:88-95`, `plot/command.nim:137`,
  `plot/page.nim:72`), against "no ids anywhere".
  
* **P3. The four views' point types repeat `subject`, `name`,
  `summary`, `shown`, `readsSelection`, `tables`, `needs`, and have
  drifted** (`map/frames.nim:42-61`, `plot/frames.nim:83-109`,
  `calendar/frames.nim:35-72`, `summary/sections.nim:28-35`):
  `CalendarFrame` has no `name` or `shown`, `summary` is a string on
  the frames but a `Line` in `CalendarData`.  The visible parts are
  the `needs` bug (Upkeep) and the string summaries (Text that shows
  its backticks).
  
* **P3. The `tables` field of frames and shades is read by nothing but
  tests**; `ff/impulses.nim:162` (`impulseTables`) exists to fill it,
  and `SectorKind.tables` (`sectors/kinds.nim:25`) too.
  
* **P3. The summary's sections write tables as styled markup and
  `summary/blocks.nim:41-196` parses them back** (rows, cell breaks,
  ranks from `em`/`hide`, number columns guessed by parsing text, used
  by `layout.nim:49`).  Two sections write tables this way
  (`ff/summarysection.nim:48-53`, `sectors/summarysection.nim:69-72`),
  besides the dead climbs one.
  
* **P3. The plot fetches one frame of one ride per request**, each a
  full `nch` worker (exec, SpatiaLite, schema check, upkeep; four at a
  time, the rest polling every 20 ms): 10 rides by 6 frames is 60
  processes (`plot/page.html:68-83`, `web/workers.nim:11, 26-43`;
  identical requests are merged).  Not measured.
  
* **P3. The worker answers through its human-readable output** (first
  line a path, as markup, the rest warnings: `web/view.nim:120-137`)
  and a file in the cache, which the server reads with a blocking
  `readFile` inside its one async loop (`web/handler.nim:88-97,
  116-134`).

## Commands and core

* **P3. The same `case parsed.kind of pkHelp/pkProblem/pkUnit/pkOk`
  block in 16 commands**, and the command's name typed as a string
  about 95 times beside its `commandName` (79 as the first argument of
  `usageError`, `unitRetry`, `failure`); `CommandDecl`'s parts tied by
  convention (`core/manifest.nim:24-34`); `head.nim:174` names the
  `log` command in the dispatcher (a `logged` field on `CommandDecl`).
  One constructor.
  
* **P3. `core/` holds about 3,800 lines that are not below every
  package**: the command line (`modes` 817, `complete`, `unitfix`,
  `ask`, `keys`), the `nch packages` view (`inventory` 543, `wrap`), a
  table library (`tabular`, used by 17 package files), the theme
  language (`theme` 991), and package errors (`FitError`,
  `ProfileError`, `XlsxError`, `ZipError`, `TemplateError`,
  `TerrainError`, `ImportError`: `core/errors.nim:14-56`), so a package
  with a failure of its own edits core.
  
* **P3. The parser** (`args/args.nim` 630, `args/usage.nim` 376,
  `core/modes.nim` 817 lines, for 16 commands): forms expanded as a
  product (`modes.nim:228`), a search for the fewest options to add
  (:379), the grammar rebuilt on every parse, request and completion
  (`args.nim:622`, `core/complete.nim:128`, `web/request.nim:54,223`);
  about 220 lines phrase messages (`modes.nim:418-640`).
  `parseOptions*` (`args.nim:325`) exported for a test.
  
* **P3. Hand-kept copies**: `builtinCommands` (`core/registry.nim:62`)
  and `allCommands` (`head.nim:20`); the head's synopsis written by
  hand (`head.nim:98`), missing `--install-completion`, `--version`,
  `--config`; `core/inventory.nim:85` building an `Access` with
  `newAccess` instead of `accessOf`; `isOption`
  (`core/complete.nim:42`) and `isOptionWord` (`core/modes.nim:115`);
  line-drawing detection twice (`core/line.nim:224`,
  `core/theme.nim:922-924`); `programStyles = baseStyles`
  (`core/line.nim:53`).
  
* **P3. Number reading written four times** (`ui/units.nim:31`
  `unitNumber`, :69 `parseTimeSpan`, `ui/ranges.nim:71` `numberEnd`,
  :217 `parseTol`); the last two lack `unitNumber`'s finite check.
  
* **P3. Packages too small to be packages**: `childasync` (18 lines,
  one user), `hashing`, `lookup`, `atomic`, `version`, `fold`.
  `editable`'s `NoSteps` (`editable.nim:14`) is used by tests only, and
  its doc names `users`, which does not use it.
  
* **P3. Names checked as strings, then parsed again with `.get`**:
  `editable.Action.names` (`editable.nim:63`) should hold parsed
  values; `ff/command.nim:55`, `tags/params.nim:163`,
  `tags/command.nim:147` (each `.get` is guarded today).
  
* **P3. Small**: docs point at `ui/style.render()`, which does not
  exist (`core/line.nim:3`, `core/theme.nim:928`; it is
  `core/theme.nim:983` `render`); `core/modes.nim:510` `discard
  least`; `core/keys.nim:61-86` leaves the tail of longer escape
  sequences (Delete, PgUp, Ctrl-arrows) as stray keys;
  `core/complete.nim:146`, the `grammar.isNone` branch, is reached only
  by tests.

## Themes

* **P3. `core/theme.nim` (991 lines) carries an expression language**
  (references, HSV, `{...}`, arithmetic, overflow guards, about
  :444-820) used by four lines of `dark.theme` (16, 37-39); its one
  caller is `themes/choose.nim`.  The drawing rebuilds the scales on
  every span (`scalesOf`, :332, from `looked`) and copies the theme on
  every `show` (`core/globals.nim:102`, `paintOf`).  Not measured.
  

## Drawing a line

* **P2. The live display cuts a line before it is drawn**
  (`library/ui/live.nim:97`, `ln.truncated(w - 1)` then
  `paint.shown`): it measures the line's characters, not what is drawn
  (`line.drawnWidth`).  Without colour (`NO_COLOR` on a terminal) the
  selection's brackets and literal text's backticks, and with
  `--no-style` the markup, make the line wider than the terminal: it
  wraps, and the block redrawn in place no longer covers it.  Cut the
  `Drawn` line instead, as the window does.
* **P3. `line.stripped` merges the line first** (`core/line.nim`,
  `merged`), so every stripped line goes through the joining of spans
  that was there for a table's gaps.  Laid out from grids, tables may
  no longer need it at all: see what still does before keeping it.
* **P3. `core/line.baseStyles` holds the window's and the summary's
  styles** (`cursor`, `jump`, `sort`, `sorted`, `fold`, `source`):
  core names what packages draw.  A package declaring its styles
  (and the theme checking them) would keep them with their users.
* **P3. The calendar's day is wider without colour** (3 columns, 5
  without: `calendar/calendar.nim`, `cellWidth`), a layout decided by
  how it will be drawn: the pattern that hid `<fill>` from
  `--no-style`, smaller.  Without colour the marks need the room; is
  one width with room for them better?
* **P3. Laid-out text after a section belongs to no section**
  (`ui/laidout.nim`, `&`): before the tree, it was the section
  above's.  Nothing makes such text; a check, or leave it.
* **P3. As markup, the window's status line is cut where it reaches
  the edge** (`ui/window.page`, `truncated` after `asDrawn`), which
  may be inside a tag (`<hide 1/1,105 · ri…`).  The markup is longer
  than the text, so it is cut more often.
* **P3. `line.markupOf` writes a newline in a span's text as it is**,
  and markup reads a newline as the start of the next line: such a line
  does not read back as itself (a line from `~"..."` never holds one;
  one made from a string may, as `wrapped` allows).

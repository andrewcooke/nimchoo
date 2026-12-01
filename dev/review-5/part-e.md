# part E: db, web, map, plot, calendar, channels, cache, log (status: done)

Read: every `.nim`, `.sql`, `.html`, `.css`, `.json` and `.cdn` file of the eight packages, `subject/views.nim` and
`subject/subjects.nim` (what the views share), `core/access.nim`, the `failure`/`warn`/`show` helpers of `core/globals.nim`,
and the map drawings of `activities` and `climbs` (for what the page puts into HTML).  Nothing was built or run.

## findings (most important first)

### E1. a frame's warnings never reach the page: on the page, the main way to see a view, they are dropped

`src/nimchoo/packages/web/view.nim:66-79`; `src/nimchoo/packages/web/handler.nim:111-136` (`page`);
`src/nimchoo/packages/map/command.nim:107-109`; `src/nimchoo/packages/plot/command.nim:183-185`

A frame's `warnings` are "said to the user" (`map/frames.nim`, `plot/frames.nim`).  The view says them with `g.warn`, which
writes to stderr.  The worker (`--worker`) prints only the paths on stdout, and the server reads only stdout when the
worker succeeds:

```nim
  if r.code != 0:
    let why = r.stderr.strip
    ...
  let lines = r.stdout.splitLines.filterIt(it.len > 0)
```

So stderr is thrown away whenever the exit status is 0.  Scenario: select some activities recorded indoors and run `nch map`.
The routes frame warns "none of the 3 activities has a route (no positions in the files)" (`activities/mapframes.nim:74`).
On the page you get an empty map with nothing to say why.  The same happens on `nch plot ff` with no model selected, and when
climbs have not been worked out ("run `nch climbs` to work them out", `climbs/mapframes.nim:128`): the hint is lost exactly
where it is needed.  You only see the warnings with `--file`.

Fix: carry the warnings with the data.  One way: the worker prints them after the paths as lines of their own, the server
passes them in a header (`X-Nch-Warnings`, JSON), and both pages add them to the caption or info line.  Another way: put them
in the file (a GeoJSON foreign member `"warnings"`; a CSV can't hold them, so the header is the one way that works for both).
Add a test in `tests/web/test_handler.nim` with a runner that writes to stderr and exits 0.
Confidence: confirmed (traced from `g.warn` to `handler.page`).

### E2. a frame that fails shows only "HTTP 500" on the page, and the log records it as served, at INFO, with no reason

`src/nimchoo/packages/map/page.html:166-169`; `src/nimchoo/packages/plot/page.html:70-71`;
`src/nimchoo/packages/web/handler.nim:186-198` (`conclude`); `src/nimchoo/packages/web/server.nim:66-72`

Both pages throw away the body of a failed fetch:

```js
.then((r) => { if (!r.ok) throw new Error(f.name + ': HTTP ' + r.status); return r.json(); });
```

The body holds the worker's message (its stderr, in a `<pre>`).  `conclude` logs every reply that is not 400/403/405 as
`lvInfo ... leServed "GET /map/activities?frame=heat 500"`, so the reason is in neither the page nor the log.  Scenario: the
database is locked past the busy timeout, or a style template has an error.  The map's caption says "could not load: heat:
HTTP 500", and `nch log failed` finds nothing.  (Only a whole-page request shows the message, because the browser renders
the `<pre>`.)

Also on the exception path in `server.nim:66-72`, `r = reply(500, e.msg)` skips `conclude`.  That reply has no
Content-Security-Policy or `nosniff` header, although `withSecurity`'s comment says they go on "every reply", and no access
line is logged.

Fix: on `!r.ok`, read `r.text()` and show its text (strip the `<pre>`, or have the server send text/plain for a frame).  In
`conclude`, log 5xx at `lvError` with `leFailed` and the first line of the worker's stderr.  Put the exception path through
`conclude` too.  Confidence: confirmed.

### E3. `map` and `plot` share `runView` but copy everything above it, and the copies have drifted

`src/nimchoo/packages/map/params.nim:34-52, 60-98`, `src/nimchoo/packages/plot/params.nim:51-75, 131-147, 165-175`;
`src/nimchoo/packages/map/command.nim:81-120, 138-171`, `src/nimchoo/packages/plot/command.nim:99-118, 168-199, 225-288`;
`src/nimchoo/packages/calendar/command.nim:39-52`; `src/nimchoo/packages/subject/views.nim:66-83`

These are written twice, the same apart from the point and the word "map"/"plot":
* `completeFrames`, `takeFrames` and `completeSubjects`;
* the `--frames` and `--frame` options, with the same help text;
* the `subject`/`frame` lines of `finish`;
* `choose`;
* the `frame:` closure given to `runView`;
* `makeFrames`: open a session, make each frame, warn, `cacheFile(...).get`, `writeAtomic`, the same three failures.

The copies already differ where they should not:
* **transactions**: map makes every frame in one read transaction ("so that the frames are made from one state of the
  database", `map/command.nim:127-133`).  Plot opens none, so the three CSVs of `nch plot ff --file` (fitness, fatigue, form)
  can come from three states of the database while an import runs.  (The ff frames write impulses in a transaction of their
  own, so plot cannot just copy map.  That should be decided once, in the shared code.)
* **warnings**: `MapFrame`'s `FrameData.warnings` is `seq[string]`, while `PlotData.warnings` and `ShadeData.warnings` are
  `seq[Line]`.  So a map frame's hint has its backticks drawn as they are (`climbs/mapframes.nim:128`).
* **the subjects table**: calendar writes its own (`registryLines`, with `wrap(fmt...)` and its own sentence) instead of
  `views.frameTable`.  Calendar's "X cannot be shown on a calendar" and `chooseFrames`' "no frame of X can be shown on a
  calendar" say the same thing in two wordings.

Fix: put the options in `subject/views.nim` as a template `frameOptions(P, field, point, view)` (the two options,
completion, help), and add a generic `makeFrameFiles` for the session/write/failure loop, with the transaction policy stated
once.  Make `FrameData.warnings` a `seq[Line]`.  Give calendar a `frameTable` overload for frames without `name`/`shown`.
This removes about 60 lines from each view, and a third view (planned in `plan.md`) would not copy them again.
Confidence: confirmed.

### E4. the kinds of file the cache holds and the server serves are listed four times

`src/nimchoo/packages/cache/cache.nim:16` (`extensions`); `src/nimchoo/packages/cache/files.nim:13-26` (`Kind`, `kindHelp`);
`src/nimchoo/packages/web/handler.nim:85-93` (`contentTypeOf`) and `:126-128` (`page`)

`extensions = ["html", "geojson", "csv"]` decides what may be written and served.  `Kind` lists the same three again (with
`downloads` and `system`), `contentTypeOf` maps them by `endsWith`, and `page` checks `endsWith` for each once more.  That
last check is also redundant: `readCacheFile` calls `isCacheFileName` just after it.  A frame format that needs a fourth kind
(`json`, say) needs four edits, and missing `contentTypeOf` serves it as `application/octet-stream` with no error.

Fix: one enum of generated kinds in `cache` (extension, media type, help), which `extensions`, `Kind`'s three entries and
`contentTypeOf` are made from.  Drop the `endsWith` check in `page`.  Confidence: confirmed.

### E5. an option's `valid` is applied only to a page's address; every command line check is written a second time by hand

`src/nimchoo/packages/util/args/args.nim:399-406` (outside my part: `valid` is stored, and read only by `web/request.pageOf`);
`map/params.nim:42-45, 69-78`; `plot/params.nim:61-64, 85-100, 117-121, 130-145`; `calendar/params.nim:66-74, 82-84`

The parser never calls `valid`, so each option that has one also checks its value by hand, with the same function:
* `--frames` uses `valid = isWord`, and `takeFrames` loops over `isWord`;
* `--activity` uses `valid = isNumber`, and its body tests `isNumber`;
* `--after` and `--before` use `valid = day`, and their body runs `parseDay`.

`calendar --shade` passes `valid = isWord`, which does nothing (calendar has no page), and `finish` checks `isWord` itself.
`map --frame` and `plot --frame` have no check on the command line except the later lookup.  This is two copies of one fact:
the check that guards the address can differ from the check the command line runs.

Fix: have the parser apply `valid` before `apply` (with a refusal generated from the metavar), then delete the hand checks.
Confidence: confirmed.

### E6. no typed way to read a blob: the readers of arrays drop to positional `?` and read one row with two statements

`src/nimchoo/packages/db/statement.nim:259-264` (`readCol` for `string` requires TEXT); `src/nimchoo/packages/channels/stored.nim:12-39`;
outside my part, the same: `importer/track.nim:23-47`, `altitude/stored.nim:72-103`, `importer/naming.nim:86-92`

The typed layer (`query`, `queryOne`, values by name) cannot read a BLOB column.  So `readStored` runs `headSql` through
`query` and then a second, positional statement for the same row:

```nim
  arraysSql* = "select gaps_s, readings from channel_series where activity_id = ? and channel = ?"
  ...
  let arrays = prepareStmt(db, arraysSql)
  arrays.bindInt(1, id)
  arrays.bindText(2, specs[ch].name)
```

CLAUDE.md keeps `prepareStmt` "for loops over thousands of rows", and this is one row.  This is the missing abstraction
behind four readers.

Fix: add `Blob* = distinct string` with a `readCol` that accepts SQLITE_BLOB (and maybe `Option[Blob]`).  Each reader then
becomes one `queryOne(tuple[start, n: int64, gaps, values: Blob], "... where activity_id = :id and channel = :channel")`,
and `headSql`/`arraysSql` become one constant (`tests/db/test_plans.nim` lists them).  Confidence: confirmed.

### E7. `cache` catches `Exception`

`src/nimchoo/packages/cache/files.nim:98-108`

```nim
  try:
    case kind
    of ckDownloads:
      removeDir dataDir(dir)
    ...
  except OSError, Exception:
    discard
```

The rules say never `except CatchableError`/`Exception` except at the top of a thread or server loop.  This also swallows a
Defect if the build turns Defects into exceptions.  `removeDir` raises `OSError`.  If the compiler wants more, list it by
name.  Confidence: confirmed.

### E8. `nch log`: a sentinel for "fine", the level matched as text, and NAME not completed

`src/nimchoo/packages/log/command.nim:40-66`; `src/nimchoo/packages/log/lines.nim:68-76`; `src/nimchoo/packages/log/params.nim:69`

* `show` returns `tuple[lines: seq[Line], problem: string]`, and `""` means "no problem" (`if r.problem.len > 0`).  That is
  the E12 class of the fourth review, left in this one place.  Return `Parsed`-like variant or raise.
* `levelStyle(level: string)` matches `"ERROR"`/`"WARN"` on the raw text.  `LogFields` already carries `level: Level` (the
  E5 fix of the fourth review), so this should be a `case` over `Level` with no `else`.
* The positional `NAME` has no `completion`.  The command and event names are known (`g.commandNames`, `LogEvent`), and every
  other command with a positional got completion with the modes.

Confidence: confirmed.

### E9. JSON put into a page's script is escaped twice over, in two copies, and only against `</`

`src/nimchoo/packages/map/page.nim:116-131`; `src/nimchoo/packages/plot/page.nim:50-52`

Map escapes with `.replace("</", "<\\/")` inline, twice, and plot has its own `scriptText`.  Plot's `renderPage` has no test
(map's has `tests/map/test_page.nim`).  Escaping only `</` leaves `<!--` alone: a value holding `<!--<script` (an activity's
name, a place's) puts the HTML parser into the "double escaped" state.  The `</script>` that follows then does not end the
script, and the rest of the page is swallowed.  The result is a broken page, not code running.

Fix: one `scriptJson(JsonNode)` in `web` (or `templating`) that writes `<` as `<` (in JSON, `<` occurs only inside
strings, so this is always valid), used by both pages, with a test.  Confidence: the duplication is confirmed; the `<!--`
effect follows from the HTML parsing rules and was not tried.

### E10. stale text since `ff` lost its page

* `web/package.nim:12,18`: "the first `nch map` (or `nch ff`)", and "`map` `ff` and `plot` contribute".  Only `map` and
  `plot` contribute `webPage` (grep `contribute(webPage`).
* `web/launch.nim:7`: "(or `nch ff`)".  `web/request.nim:77`: "offered by the packages that have them (`map`, `ff`)".
* `web/libraries.cdn:18`: "the chart of `nch ff`" (now `nch plot`).
* `cache/package.nim:3`: "CSV for `ff`".  `cache/cache.nim:3`: the example `ff-model-1-hourly.csv` is not a name anything
  makes now (`plot-ff-fitness.csv`).
* `cache/command.nim:3`: "so deleting needs no -f" (there is no `-f` anywhere now; it asks).
* `map/frames.nim:31`: the example warning "worked out the climbs of 3 activities: 2 new climbs".  Frames only read now (the
  climbs frames say "N activities have no climbs worked out").
* `db/sqltext.nim:157`: `jsonList`'s doc shows `json_each(?)`, and a `?` is now a compile error.
* `db/statement.nim:113`: `bindReal(float)`'s doc, "an absent one binds nothing", is copied from the `Option` overload.
* `subject/subjects.nim:54` (outside my part): `takeSubject` says "`tooMany` is for the views to check", but there is no
  `tooMany`: the modes allow one SUBJECT.

Confidence: confirmed (grep).

### E11. smaller

* `db/statement.nim:133-138`: `bindOptText` binds NULL for `""`, a sentinel beside the `Option` overloads that `bindInt` and
  `bindReal` have.  It has one user (`importer/seen.nim:128`).  Make it `bindText(Option[string])`.
* `db/command.nim:47`: `", " & humanBytes(free) & " free"` in a file that imports `strformat` (still open from E14 of the
  fourth review).
* `web/webopts.nim:122`: `--stop --port 0` is accepted and asks port 0 ("no server is running on port 0").  That is
  harmless, but 0 means "any free port", which `--stop` cannot use.  Refuse it in `takePort` for the stop mode, or say so.
* `web/handler.nim:178`: the 403 says "open the address that `nch {logCommand}` printed", where `logCommand` is the command
  that started the server, not the page asked for (`nch plot` while you open a map).  Say "the address an `nch` view printed".
* `calendar/command.nim:226-233`: `choose`'s result is matched with `of pkUnit: raiseAssert`, while map and plot use
  `if chosen.kind != pkOk`.  Two shapes for the same step (E3's helper would settle it).
* `calendar/calendar.nim:246`: `legendLine`'s doc shows `1,254.1` but it formats `{hi:.1f}` (no thousands separator, unlike
  the `ui` numbers).

## the fourth review's open findings

* E1 (one failed reply stops the server), E2 (busy timeout, `begin immediate`), E3 (a text with a tail): **gone**
  (`server.nim` catches per request; `busyTimeoutMs`, `beginWrite`/`writing`; `prepareStmtAs` refuses a tail and an empty text).
* E4 (`nch log` drew its own colours): **gone** (`show` gives `Line`s, `run` uses `showAll`).
* E5 (the log's format known twice): **mostly gone** (`core/logfile.parseLogLine`, `Filter.count: Option`).  `levelStyle`
  still reads the level as text (E8 here).
* E6 (CSP repeating `libraries.cdn`): **gone** (`libraries.contentPolicy`, tested).
* E7 (web steps written twice): **gone** for the web steps (`web/view.runView`; `ff` has no page now).  The layer above them
  is copied between map and plot instead (E3 here).
* E8 (empty selection), E9 (choosing a subject): **gone** (`views.stopIfEmpty`, `chooseSubject`).  Calendar's subjects table
  is still its own (E3).
* E11 (`--port` sentinel): **gone** (`Option[int]`).  `--stop --port 0` remains (E11 here, trivial).
* E12 (sentinels): **gone** for the token (`TokenResult`), `leave()` (`Option`) and `freeSpace` (`Option`).  The authorizer's
  `caller == ""` is left on purpose (TODO 7).  `bindOptText` and `log.show` remain (E11, E8).
* E13 (`ff --file` twice): **gone** with `ff`'s page.  A related point is that plot makes its frames in separate transactions
  (E3).
* E14: **gone** apart from `db/command.nim`'s `&` (E11).

## what holds

* **The access model**: the package is worked out when the program is compiled, at every entry point (`query`/`execute`
  macros, the `Sql` templates, `prepareStmt`, `execScript`, `initMultiInsert`).  The authorizer is installed per connection
  with its `Access` kept alive, and the tail of a text is compiled under the same check.  Contributors may widen reads only,
  and cascades and their parent lookups are allowed by foreign key.  `nch db` reads every table on a connection of its own
  with `query_only`.  I found no path that writes another package's table.
* **The server's rules**: GET only, our Host, the token by cookie (`SameSite=Strict`, `HttpOnly`) or once in the address
  then redirected, `/status` and `/stop` only with the header token, routes and values made from the worker's mode
  (`pageOf`, `grammarOf(...).match`), and paths checked as cache names with no directory.  The worker's named file must be
  in `user/`.  Each request's failure is caught, and runs of the same arguments are shared and limited (`workers.nim`).
* **One server across builds and databases** (`launch.nim`): an identity check, a stop-and-replace for another build, and a
  refusal for another database or user.
* **The views**: `runView` makes the four web modes the same for map and plot, and `webModes` gives both the same mode
  lines.  `chooseSubject`, `chooseFrames`, `frameTable` and `stopIfEmpty` are shared.  The map page knows no frame; the
  drawings escape names with `helpers.text`.
* **channels**: one table of channels (`specs`) drives reading, packing, ranges and warnings.  `unpack` refuses any
  inconsistent row with a `StoreError` and no Defect (overflow is guarded before the addition).  NaN and inf are dropped
  before arithmetic.
* **calendar**: its widths have a compile-time assert and tests against `calendarWidth`, and the shading is pure and tested.
* `{.push raises: [].}` is everywhere it should be.  Every command has the same `parseArgs` -> `Parsed` -> help / usage
  error / unit retry shape, with modes declared as mode lines.

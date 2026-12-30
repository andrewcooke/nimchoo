# Nim: duplicates and missing abstractions

**Verdict.** The churn left less Nim duplication than feared: `map/lines`, the small maps and the sector kinds are sound. Three things are missing: one type for "values at instants" (and distance at an instant), one shape for "a file a view makes", and closures where the extension points insist on `{.nimcall.}`. The clearest duplicate is a second altitude blend, now kept for one plot only.

**Method.** All references were read in the code. Findings 1 and 3 were also partly built and run in a copy, now deleted. Line counts are estimates. Paths are under `src/nimchoo/pkg/`.

## Findings

### 1. The altitude is blended by two functions; one now serves only the map
- **Evidence:**
  - `activity/altitude/blend.nim:151` `blendStretch` (read back at each position) and `:185` `profileOf` (on 5 m steps) both write the rule for voids, clipping and missing levels.
  - The program's only caller of `rideAltitude` (`:253`) is `altitude/maplines.nim:17`. Climbs, bests, ascent, the profile section and the map's gradients all use `rideProfiles`.
  - HISTORY (2026-12-02, C4/C5) already says "`rideAltitude` is gone too".
- **Do:** make the altitude and gradient lines one function, `profileLine(values: proc(p: Profile): seq[float])`, with `p.elev` or `p.gradients(m)`.
- **Vanishes:** `blendStretch`, `rideAltitude`, `blend.at`, `altitudeLine`; about 80 lines. The blend's tests move to `profileOf`: many cases in `test_blend.nim`, plus `test_fill.nim`, `test_profile.nim` and `support/fixes.nim`.
- **Measured:** three real FIT files with synthetic terrain, at the plot's 10 m steps.
  - Every step that had a value still has one.
  - The mean difference is 0.03 to 0.12 m. The worst is 5.8 m, on a sparsely recorded ride; I did not look into it.
  - Time per ride: 1 to 61 ms before, 4 to 61 ms after.
- **Effort:** small in the source, medium with the tests. **Sure.**

### 2. A view's file is described by four types and made through three layers
- **Evidence:**
  - `web/view.nim`: `Made` (a result or an exit status), `Written`, and `makeFrameFiles[T]` with two closures.
  - `map/lines.nim:49`: `FileText`, which is `Written` without its name, kind and notes. `map/command.nim:82` `makeFile` converts one to the other for a "sequence" of one name.
  - `makePage` is written twice, with the same error ladder (`map/command.nim:216`, `plot/command.nim:171`).
  - The map's page opens three sessions (the mark, `valuesHad`, `selectedPicks`), hence the comment "the mark first: a selection made meanwhile…".
- **Do**, in `web/view`:
  ```nim
  FileText = object      # text, notes, warnings
  ViewFile = object      # stem, kind, tables, make: proc(st: Session): FileText
  View = object          # command, address, query, nothing, asked
    page:  proc(st: Session): string        # may raise TemplateError
    data:  proc(name: string): Option[ViewFile]
    files: seq[ViewFile]
  ```
  `runView` alone opens the session, asks for upkeep, writes, and reports errors.
- **Keep:** upkeep is in `registry`, above `web`, so `runView` must be handed it as a closure (as `prepare` is now) or move up beside `subject/views`.
- **Vanishes:** `Made`, `Written`, `makeFrameFiles`, `makeFile`, both `makePage`s, statuses inside results, and the race with its comment. `makeData` becomes a choice of `ViewFile`. About 100 lines.
- **Effort:** medium. **Sure** of the duplication, fairly sure of the shape.

### 3. `{.nimcall.}` in the contributed types forces a wrapper per value
- **Evidence:**
  - `activities/maplines.nim:48,77` (`lineMaker`, `makerOf`) and `altitude/maplines.nim:33` (`gradientMaker`); two of these comments say a nimcall proc "cannot hold" the value.
  - `ff/plotframes.nim` and `ff/calendarshades.nim`: three wrappers each.
  - `climbs/subject.nim` and `segments/subject.nim`: six procs each. With the kind's name masked, the files differ only in two hint texts, a header comment and import order.
- **Do:** make these proc types closures. Then one `sectorContributions(kind, values, summary, emptyHint)` in `sectors` gives the subject, the two sections and the inset.
- **Vanishes:** two templates, `makerOf`, about 18 wrappers, and most of both `subject.nim` files; about 120 lines.
- **Checked:** with `MakeLine` a closure, the whole registry compiles and the altitude line runs. Not tried for `Subject`, whose `const` values would become `let` or a proc.
- **While there:** segments' `emptyHint` says only an import selects them, but `nch segments` has `--select`.
- **Effort:** small to medium. **Sure.**

### 4. No type for a reading at an instant, nor for distance at an instant
- **Evidence (a value at an instant):** `(UnixTime, float)` (`series/stored`), `LinePoint` (`map/lines.nim:21`), `Point` (`plot/frames.nim:23`), `Lump` (`ff/calc.nim:51`) and `Height` (`altitude/stored.nim:15`). The loop `result.add (int64(t), v)` appears in each map-line reader.
- **Evidence (distance at a time):**
  - `Running` and `atTime` (`bests/windows.nim`) against `Along` and `at` (`map/lines.nim:103-121`). They are the same interpolation, one clamping at the ends and one giving none.
  - `bests/work.distanceOf` and the `lnDistance` line read the same series, one in metres and one in km.
- **Do:** in `library/readings`, `Sample = tuple[t: UnixTime, value: float]`, and one `Running` with `at(t): Option[float]`, in metres. `bests` asks for the ends itself.
- **Vanishes:** `LinePoint`, `Point`, `Height`, `Along`, `atTime` and the conversions. `Lump` can stay as a named alias, since it means something else.
- **Effort:** medium, mechanical. **Sure.**

### 5. `MapLine` is a variant where four of the five kinds must occur exactly once
- **Evidence:** `map/lines.nim:58-88`, and `theLine` with its run-time `doAssert` (`map/command.nim:76`). `lnDistance` and `lnPath` always come from the same package and are always used together.
- **Do:** three points, each with a plain type.
  - `MapLine`: only a value to plot.
  - `MapRides`: the tables, `along`, `path` and `routes`, from `activities`.
  - `MapPlaces`: from `sectors`. Any number may contribute, and they are joined.
- **Do not** let the map read `series` itself: a view may not use the spine beyond `user` (PACKAGES, pgkinds).
- **Vanishes:** `LineKind`, `linesOf`, and three of `theLine`'s four uses. Best done with finding 2.
- **Effort:** small. **Sure** of the evidence; the shape is a judgement.

### 6. The frame machinery in `subject/views` is generic for one user
- **Evidence:**
  - Only `plot` uses `AskedArgs`, `Asked`, `askedOf`, `frameOptions`, `chooseFrames`, `ViewChoice` and `chooseView`.
  - `plot/command.Chosen` copies `ViewChoice` field by field (`:69-80`).
  - Only the map uses `selectedPicks` and `picksJson`.
  - The comments still say "a map".
- **Do:** move the first group to `plot` without `[T]`, and the second to `map`. Keep `subjectDoc`, `chooseSubject`, `framesFor`, `frameTable` and `stopIfEmpty`, which the calendar shares.
- **Vanishes:** `Chosen` or `ViewChoice`, the generics, one template; about 40 lines net. It also lessens the BUGS entry "four views' point types repeat", whose reference to `map/frames.nim` is stale.
- **Effort:** small. **Sure.**

### 7. Days are worked out in five places
- **Evidence:**
  - `dayStart` and `civilOf` are identical in `ff/curve.nim:41-49` and `plot/command.nim:82-90`; `secondsPerDay` is also in both packages.
  - "yyyy-MM-dd in a zone": `importer/describe.nim:61` `dateText`; `:65` `dayText`, the same body, added 2026-12-29, with no caller I could find; `ff/curve.localDate`; `sectors/listing.nim:137`; and written out in `tags/devices.nim:158` and `names/naming.nim:137`.
- **Do:** `library/time/days.nim` with `dayText(t, zone)`, `civilOf` and `dayStart`. `calendar.dayOf` can use `dayStart`.
- **Vanishes:** about 40 lines.
- **Effort:** small. **Sure.**

### 8. A line on the ground has about six representations
- **Evidence:**
  - `geo/position.Position` exists, yet `LonLat` (`roads.nim:28`), `Point` (`smallmap/drawing.nim:24`), `GateLine` and several bare `tuple[lon, lat]` say it again.
  - Parallel lists are declared apart in `names.Part`, `match.Path`, `gap.Trace` and `profile.Profile`.
  - Converters: `wayOf`, `timed`, `ridePaths`, `climbPath`, `passOf`, `smallmap/reading.nim:36`.
  - Length by summed haversine is in `efforts.nim:62` and `segments/work.nim:143` (identical), `climbs/naming.nim:53`, `segments/detect.nim:78`, `roads.nim:197` and `blend.nim:54`.
- **Do, in two steps:**
  1. Use `Position` everywhere, and add one `lengthM(openArray[Position])` in `geo`.
  2. Split `Path`: a sector's route becomes `seq[Position]` (altitudes beside it when it is written); a ride's stretch is already `seq[Coord]`.
- **Vanishes:** the aliases, most converters, and "empty for a sector" and "may be empty" in `Path`.
- **Caution:** step 2 is in the matcher's hot loop. Time it before and after.
- **Effort:** step 1 small, step 2 medium to large. **Sure** of step 1; step 2 is a guess until timed.

### 9. "Which activity" is read three times
- **Evidence:** `activities/subject.nim:21-37`, `sectors/ranks.nim:55-79` and `activities/rows.nim:34` each write the start, end, sport and `nullif` place and name columns, then build an `ActivityInfo`.
- **Do:** `infoColumns` (SQL) and `infoOf(row)` in one place. `tags` is the lowest package that knows the sport; the importer cannot.
- **Why:** the BUGS entry on `start_place` and `name` holding '' would then be fixed in one place.
- **Effort:** small. **Sure.**

### 10. `imported.nim` is written twice, and climbs ask twice
- **Evidence:** `climbs/imported.nim` and `segments/imported.nim` differ in words. Climbs also query again to sort by gain, although `ofActivities` already returns `climbKind.natural`, which is gain, greatest first.
- **Do:** `sectors.selectAfterImport(kind, verb)`.
- **Vanishes:** about 50 lines and one query.
- **Effort:** small. **Sure.**

### 11. Small ones
- `activities/maproutes.nim:20` has its own `metresPerDegree = 111320.0`, against `geo.metresPerDegree`, "the one figure". (`db/distance.nim:27` has 111,320 too, in a bound; I did not check whether that is deliberate.)
- `func isNaN` is written three times in `altitude` (`blend`, `ascent`, `profile`); `std/math` has it.
- The shared help of `--worker` (`webopts.nim:62`) speaks of `--frame`, which `map` does not have.
- `sectors/mapplaces.nim:33` calls the whole `describe` to keep one cell as the name. This is the known BUGS entry, moved here from `mapframes.nim`.

**Order I would take:** 1, 7, 10 and 11 (quick); then 3; then 2 with 5 and 6; then 4; then 8 and 9.

## Good: leave alone
- `smallmap`: `mapinset` in `activities` and in `sectors` share all the drawing and differ only in what is bright. The web map shares no useful drawing code with it: one is braille, the other sends corners to the browser.
- `rideProfiles`, `believed` and `readTrack` are each the one way to read their thing. The map's plots show the readings that the figures count.
- `SectorCommand[E]`: the commands of climbs and segments are truly one.
- `climbs/work` and `segments/work` look alike but are different algorithms sharing `addMatched`. Merging them would add a concept.
- `web/handler` and `request`: a pure decision, then one slow step.

## Not looked at
- The JavaScript, CSS and templates; `core/`; the argument parser; `format/`.
- `reference/` beyond its geometry; `bests` beyond its readers; the window (`library/ui`).
- Tests, except where a finding touches them.
- Timings on the real database.

# part C: climbs, altitude, geo, near, names (status: done)

Read: every file of the five packages, `dev/terrain.md`, the fourth review's part C, and where the code leads
(`importer/track.nim`, `activities/activityframes.nim`, `util/args/args.nim`, `download/handle.nim`, `tests/altitude/`).
Nothing was built or run.

## findings (most important first)

### C1. `nch landmarks --add NAME --search "" --pick 1` crashes (a Defect from input)

`names/params.nim:214-218` (`finish`, `lmAdd`), `util/args/args.nim:199-203`.

```nim
    let source =
      if raw.search.len > 0:
        Suggest(kind: skSearch, text: raw.search)
      else:
        Suggest(kind: skNear, near: raw.near.get)
```

`--search` is a `text` option that keeps any value, `""` included, and the parser records the option as typed whatever its
value (`seen.typed.options.add (k, name)`), so the mode `--add NAME (--search TEXT ...) --pick N` matches.  `finish` then
decides between search and near by `raw.search.len > 0`: an empty search falls through to `raw.near.get` on a `none`, an
`UnpackDefect`.  The same with `--search=`.  (`nch landmarks --search ""` alone lists the 30 biggest features, since
`instr(x, '') > 0` holds for every name.)

Fix: hold what was given as `Option[string]` (or refuse an empty `--search` in the option, as `climbs --edit` and `--names`
refuse empty text) and choose the source by which option is set, not by the length of a string.  A test with `--search ""`.
Confidence: confirmed.

### C2. `nch landmarks --near PLACE` prints the place it chose without its closing bracket

`names/command.nim:72` and `:134`.

```nim
    (pos: (lon: p.lon, lat: p.lat), said: " (" & p.said & ")")
...
          g.show(osErr, plain(near.said.strip(chars = {' ', '(', ')'})))
```

`resolved` wraps the note in brackets for `--add ... --at PLACE`; `--near` takes them off again with `strip`, which removes
*every* trailing `)`.  The note almost always ends in one: `describe` is "El Toyo, a feature (FRM, CL)", and the others
listed after it end the same way.  So `nch landmarks --near toyo` says "El Toyo, a feature (FRM, CL" (only "...; and 4
more" survives).  The class: a string built with decoration and then un-built.

Fix: `resolved` returns the note bare (`Option[string]`), and each caller decorates it as it needs.  Confidence: confirmed.

### C3. The blend is biased at the ends of every stretch: a climb that starts or ends at a break loses height

`altitude/blend.nim:71-90` (`smoothed`), `:124-135`; `tests/altitude/test_blend.nim:105`.

`smoothed` divides by the weights it used, so at the first and last steps of a stretch the Gaussian is one-sided: the
mean of a half-normal is about 0.8 σ, so on a gradient g the smoothed terrain is off by about 0.8 σ g at each end (8 m at
10 %, 16 m at 20 %), upward at a stretch that starts climbing and downward at one that stops at a top.  With the device's
altitude the term `device − smooth(device)` has the same bias with the other sign and cancels it, but only while it is under
`detailCapM` (15 m: up to about 19 %).  Without the device's altitude (139 of the author's rides, which the terrain model
was meant to give climbs to) nothing cancels it.  Scenario: a 2019 ride with no altitude that starts at home at the foot of
an 8 % climb of 90 m, or one stopped by hand at the café at the top (the stop is a break, so the stretch ends there): the
climb's gain falls by about 6 m at that end, under the 80 m a climb needs.  The plotted line has the same step at each
break.  The test of the terrain-only blend checks only 500 m to 4,500 m of its 5 km slope, which is where the ends would
show (at x = 0 the error is about 3 m on its 4 % slope).

Fix: extend each end before smoothing so that a straight slope is kept, e.g. odd reflection about the end value
(`2·x[0] − x[k]`), or smooth the difference from a line fitted over the last σ; a test on a slope that checks the ends.
Measure the climbs of the rides without altitude before and after (dev/terrain.md's method).  Confidence: plausible (the
arithmetic and the test's window are certain; the effect on the catalogue is not measured).

### C4. A ride's altitude is the same type as the device's: "never reads the device's" is a convention

`altitude/blend.nim:184` (`rideAltitude: Option[Track]`), `importer/track.nim:77` (`readTrack: Track`),
`climbs/profile.nim:47` (`buildProfile(coords: openArray[Coord])`).

dev/terrain.md decision 1 is that a ride has one altitude, worked out only in `altitude`.  But `rideAltitude` returns a
`Track` with the blend written over `Coord.alt`, and `readTrack`/`readPositions` return the same type with the device's
altitude in the same field.  Nothing stops a future caller handing `readTrack` to `buildProfile` (the climbs would then be
the device's again), and `work.rideOf` already reads other rides with `readTrack`, where only the positions happen to be
used.  CLAUDE.md: "compiler-checked is better than convention (distinct types)".

Fix: `rideAltitude` returns its own type (a distinct `RideTrack`, or positions with an `altitude` field the device's type
has not), and `buildProfile` takes only that; or `readTrack` stops carrying `alt` for everyone but `altitude`.  Confidence:
confirmed (design weakness, not a present bug).

### C5. The distance along a stretch and the 5 m resampling are written twice, and the climbs resample a resampled line

`altitude/blend.nim:33` (`stepM = 5.0`), `:44-69` (`distances`, `onSteps`), `:92-104` (`at`); `climbs/profile.nim:19`
(`stepM* = 5.0`), `:50-97`.

The blend puts the device and the terrain on steps of 5 m along the ground, smooths them and reads the result back at each
position; `buildProfile` then measures the same distances again (haversine, the same sum) and puts the blended values back
on steps of 5 m.  Two constants that must agree, two interpolators, and a second interpolation of a line that was already on
those steps (the blend's own doc says it works "as `climbs/profile` does").  `altitude` cannot import `climbs` (the
dependency runs the other way), which is why it was copied.

Fix: one "distance along the stretch / values on even steps" in `altitude` (or `geo`), used by both; better, `altitude`
offers the stretch on its steps (distance, position, time, altitude) and `profile.nim` becomes a call to it.  It removes
`profile.nim`'s resampling and one `stepM`.  Confidence: confirmed.

### C6. `Spot` is a bag of fields with a "none" kind, not a variant; two callers assert on kinds they cannot get

`near/near.nim:13-30`; `climbs/found.nim:84,107-108`; `names/command.nim:73-74`; `climbs/params.nim:32,284`.

```nim
  Spot* = object ## a point as given to `--from` or `--near`
    kind*: NearKind          # nkNone, nkPoint, nkPlace, nkLatest, nkPrevious
    lat*, lon*: float ## for nkPoint
    place*: string ## for nkPlace: the name as given
```

`nkNone` stands for "not given" beside an `Option` that could say it (`Where.given` is a third way of saying the same), the
fields of every kind exist on every value, and `lat, lon` duplicates `geo/position.Position`.  `climbs` and `landmarks`
parse with `references = false`, so they can never see `latest`/`previous`, yet the type makes them handle them:
`raiseAssert "climbs read no latest or previous"`.  CLAUDE.md: "parse, don't validate ... variant objects ... no
sentinels".  (Small, same function: `parseSpot` takes anything starting with a digit for a badly written position, so a
place such as "25 de Mayo" cannot be named; and `spotHelp`'s two examples differ, 38.72,-9.14 and -33.42,-70.63.)

Fix: `Spot` a variant on `point: Position | place: string | latest | previous`, `Option[Spot]` for absent; a narrower `Place`
(point or name) for the readers without references, so the impossible branches go.  Confidence: confirmed.

### C7. A landmark's name is checked by hand, with "" for ok, and differently from a climb's

`names/landmarks.nim:29-46` (`problem`), `names/params.nim:204-206`; `climbs/params.nim:97-111` (`nameProblem`).

`problem` returns `""` when the values can be a landmark (CLAUDE.md: no "" for ok); `nameProblem` beside it in `climbs`
was moved to `Option[string]` after the last review.  The two check the same things (empty, at most 60, control
characters) written twice, and have drifted: `climbs` counts characters (`runeLen`), `landmarks` bytes (`t.len > 60`), so
`--add` with a 35-letter Spanish name of many accented letters is refused as "more than 60 characters".  `finish` also
calls `problem(raw.name, 0.0, 0.0, raw.radiusM)` with a made-up position to check the name and size after parsing, and
`addLandmark` checks it all again; the message says "the radius is from 100 to 20000 metres" for the option `--size`.

Fix: one name check (characters, `Option[string]` or a `PlaceName` distinct type from a parser) used by both; `--size`
refuses out of range in its own option (as a parsed value), and the message names `--size`.  Confidence: confirmed.

### C8. `nch landmarks --delete NAME` asks before it knows there is such a landmark

`names/command.nim:104-110`.

`askDelete(g, "the landmark " & d.name, ...)` comes first, then `removeLandmark` says whether one existed.  Scenario:
`nch landmarks --delete Farelones` asks "delete the landmark Farelones? [yN]", and on `y` fails with "there is no landmark
called 'Farelones'".  The question also repeats the name as typed, not as stored (the match ignores case and accents).

Fix: look the landmark up first (by folded name), fail if none, ask with its stored name, then delete it by id.
Confidence: confirmed.

### C9. Reading a stored climb's route, and the "damaged data" message, written three times

`climbs/work.nim:148-159` (`sectorsThrough`), `climbs/mapframes.nim:50-59` (`gatesOf`), `climbs/naming.nim:41-48`; the
message also `climbs/overlap.nim:71`.

Each does `parseLineString(st.db.scalar(Option[string], "select AsText(route) from sector where id = :id", id = id))`, and
two of them then raise the same sentence ("climb N has a route that cannot be read (damaged data): run `nch climbs --all
--delete` and ask for the climbs again"), the third its own.  CLAUDE.md: a missing abstraction is the bug.

Fix: `readRoute(st, id): Path` (raises the one message) and `tryRoute(st, id): Option[Path]` for naming, which skips;
`overlap` uses the same message.  Confidence: confirmed.

### C10. The naming rules rank kinds two ways, and the codes are not all in `codes.nim`

`names/activity.nim:45-57` (`destKind: int`, 0 for "not wanted"), `names/climbpick.nim:45-52` (`kindOf: Option[PickKind]`),
`names/codes.nim` ("in one place so that the rules for activities and for climbs cannot drift apart").

The climbs' rules are an enum in order of preference with `Option` for none; the activities' are integers 1 to 6 with 0 as
the sentinel, documented in a comment.  And the codes the module was made to hold are still inline in both: `["RDGE",
"SPUR", "VAL", "CNYN"]` in `kindOf`, and the parks, lakes, ranges, farms of `destKind` (where `MTS`, also in `peakCodes`,
and `HLLS`, also in `hillCodes`, are typed again).

Fix: a `DestKind` enum with `Option`, as `PickKind`; the code lists in `codes.nim`.  Confidence: confirmed.

### C11. No cache directory: the terrain stops `nch climbs`, the names say nothing

`altitude/ensure.nim:47-50`, `climbs/command.nim:130` (`workOut`, before any list); `climbs/naming.nim:85-87`.

When `cacheDir()` is none (no `NCH_CACHE`, `XDG_CACHE_HOME` or `HOME`, as under some cron jobs), `ensureTerrain` raises a
`DownloadError` as soon as one ride lacks its heights, and `nch climbs` fails without listing even the selection, though
everything it would list is in the database.  In the same command, `nameClimbs` in the same situation returns `none` and
says nothing.  The design's rule for a ride without heights is "warn and leave the work undone".

Fix: one behaviour for both: a warning and the work left (the climbs wait, as offline), and the list shown.  Confidence:
confirmed (rare in practice).

### C12. `climbs --names TEXT` silently drops a text no climb has; `activities --climbs TEXT` refuses it

`climbs/attempts.nim:64-75` (`namedClimbs`), `climbs/criterion.nim:35-41` (`resolveClimbs`).

The fourth review's C5 is half done: both now use `report.climbsNamed`, but `namedClimbs` throws away which text matched
nothing.  `nch climbs --names farelones` says "no climb meets the criteria"; `nch activities --climbs farelones` says "no
climb has 'farelones' in its name ...".  Two answers to the same typo.

Fix: `foundClimbs` puts a note (or the same error) for each text with no hits.  Confidence: confirmed.

### C13. Stale text

- `names/climb.nim:1,3`: "see TODO.md, task 13 and 15" (no such tasks) and "a landmark (landmark/)" (it is
  `names/landmarks.nim`); `names/activity.nim:1,13` and `names/shape.nim:1`: "TODO.md, 'Names refactor and activity
  naming'" (gone) and "(landmark/)" again.
- `altitude/imported.nim` `failed`: "the terrain heights of the new activities could not be stored": it does every
  activity that lacks them (its own doc says so).
- `climbs/duplicates.nim:1`: "at least four fifths"; the query and the help say more than 80 %.
- `geo/package.nim`: the package's documentation names `box.nim` and `cells.nim` but not `position.nim`.
- `names/climbpick.nim` `Pick.tier`: "1, 2 or 3"; a landmark is given tier 0 (`names/climb.nim`).
- `climbs/001-schema.sql:40-42`: `climbs_done` "with which version of the method", and "an activity with no ... altitude
  is recorded too" (it now waits for its heights or gets climbs from the terrain).  A fragment: for the next squash.

Confidence: confirmed.

### C14. The blended altitude can be a NaN where the device has a value

`altitude/blend.nim:131-133`.

```nim
    elif c.alt.isSome:
      let detail = c.alt.get - level.at(d[i])
      result[i] = some(t + clamp(detail, -cap, cap))
```

`level` is NaN where no step within 3 σ has a device value, and a step has one only when both positions round it have an
altitude (`onSteps`).  A position whose altitude is isolated (its neighbours have none, or the device writes altitude on
every other record) gets `some(NaN)`: `clamp` passes NaN through.  The plot draws it as a gap and the profile as no
altitude, so the terrain's value is lost there rather than anything breaking.  The author's rides have altitude on every
point of a stretch or on none (fourth review, C2), so this is latent.

Fix: where `level` is NaN take the detail as 0 (the smoothed terrain alone), and a test with an isolated reading.
Confidence: plausible.

### C15. The mode lines are matched to their enum by position

`climbs/params.nim:79-87,141-156`, `names/params.nim:23-28,75-88`; `util/args/args.nim:574`.

"The modes, in the order of `ClimbMode`": two lists kept in step by hand, of which only the count is checked
(`doAssert spec.modes.len == ...`).  Swapping two lines (`--retired` and `--duplicates`, say) compiles and runs the wrong
action.  This is the parser's design for every command (outside my part), so it is one change: `modes: array[M, Mode]`
lets the compiler check it.  Confidence: confirmed.

## the fourth review's open findings

- C1 (`start_m`), C3 (`--auto` offline), C6 (`--duplicates` help, now made from `nearCopyLimit`), C7 (the `near` package),
  C13 (`nan`: `classify` in `parsePosition`, `parseDistance`): **gone**.
- C2 (interpolating across a gap): **settled**; with the blend every position has an altitude where the terrain has one.
- C4 (naming warnings unstyled): **gone** (`say warnLine(...)` takes a `Line`).  Left: the `left` warning is still not
  logged, though the damaged one is (`climbs/naming.nim:92-97`).
- C5 (matching a climb's name three times): **mostly gone** (`climbsNamed`); the leftover is C12 above (`findShown` is a
  different, exact rule, rightly separate).
- C8 (sentinels): `nameProblem` and the category are `Option` now, and `sector.name`'s null/'' is allowed by the rule of
  2026-11-25: **gone**; the same rule break has turned up in `landmarks.problem` (C7 above).
- C14 (dead code, stale text): **gone** in climbs (`climbLine`, "(4/5)", `"unnamed"`, `ridesUp*`); new stale text is C13
  above.
- C15 ("sectors" in the delete): **gone** (`describe(Counts)` says climbs).  Left: `workedText` (`climbs/report.nim:160-166`)
  still makes plurals by hand where `counted` exists, and `climbs/imported.nim:55` builds its "named ..." line with `&`.
- C9 to C12 (`cache`, `download`) are not in this part.

## what holds

- `altitude` matches dev/terrain.md: one file knows the source (`terraintiles.nim`, behind `load`/`elevation`); heights are
  stored raw with their own times (shared `putGaps`); the blend is the formula the design states, with the clip; a ride
  without heights waits (`ensureClimbs` stops at the first, the plot draws nothing and its summary says so); never a failure
  stored; a bad tile is refused, deleted and fetched again; the import's step comes before the climbs' by dependency.
  The only reader of the device's altitude is `altitude` (checked by grep), and the plot and the climbs both use
  `rideLayers`/`rideAltitude`.
- `climbs`: transactions per activity and for `clearClimbs` and the selection; the spatial work is joins on cells and
  SpatiaLite; damaged routes are refused everywhere they are read; params are variants on the action; the modes are
  declared like every other command's.
- `near` is now the one place for `--from`/`--near`/`--radius` (help, defaults, reading); `geo/position` and `geo/box` are the
  one reader of a position and the one box (date line included); `withinSql`'s bounds are sound.
- `names`: values are bound by name throughout, except the virtual table's path in `countries.nim:52-55`, which cannot be
  bound and says so; `placeNamed` and its matching are one place used by activities, climbs and landmarks.

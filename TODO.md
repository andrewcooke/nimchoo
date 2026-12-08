# TODO

Open work only, in the order agreed with the author (2026-12-06: the sixth review's plan, `dev/review-6/plan.md`, which
takes in the summary's parts that were §1 here; its step 1, the wiring made visible, is done): the neutral ride, an activity's values with the
summary's statistics, then segments.  Finished work is in git and in dev/HISTORY.md (with the
reasoning behind decisions); the reviews are in dev/REVIEW.md (the sixth on top, the package structure, with its plan in `dev/review-6/plan.md`; the others as appendices E, D, C, B and A).
When something here is done, delete it (in the same commit).  Design steps are discussed with the author before they start.

## 1. The sixth review's plan (`dev/review-6/plan.md`, agreed 2026-12-06)

Each step is discussed with the author before it starts; the plan has the detail and the reasons.  The numbers are the
plan's (step 1 is done).

2. **The neutral ride** (medium).  (2a done: `UnixTime` is the library `time`; `fit/time` keeps FIT's own seconds, and
   only the importer depends on `fit`.)  (2b done: `readings`, a library, names what a device
   measures; FIT's field names are one table, `fit/readings.nim`; the importer reads every reading, and a step no longer
   names fields.)  (2c done: one store for every series, `series` (spine), float64 values in the reading's unit; `track` and
   `channels` gone; position a series of pairs, altitude a series of its own.)  (2d done: `ride`, a library, the recording a reader gives and the
   activities `finish` makes of it; the FIT half is `fit/activity.nim`; the sport is text in our words.)  (2e done:
   `importer/readers.nim` names the formats, by extension, and makes their readers; nothing else in the importer names
   FIT.)  (2f done: naming at import is `names`' contribution to `importer/after`, which is
   called after every import, and a contribution that fails makes the exit status 1).  (2g done: the rules of the
   low pgkinds are `core/kinds.pgUses`, checked on every declared dependency by the imports test.)  Step 2 is done.
3. **An activity's values, and the summary's statistics** (dev/summary.md, parts B, C and E).  (3a done: the design is
   `dev/values.md`, decided with the author 2026-12-06; its first part, values of one item, was tried early and changed: one climb, never several.)
   (3b done: `altitude` and `ff` present their own frames and shade, by subject name, checked by a test; a plot breaks
   the lines of one activity at its subject's gaps.)  (Values per ride begun: the point `subject/values`, and
   `activities`' distance, active and elapsed made from it; `climbs`' gain, length, gradient and efforts too (range
   options, `--sort` keys, the efforts' column and total); and `ascent`, from `altitude`, an SQL function of its own
   (`db/functions`), measured, and stored after an import (`ride_ascent`).)  (`climb-time`, a value of one climb, done 2026-12-07: `--climb-time CLIMB RANGE`, `--sort climb-time:CLIMB`;
   `climb-rank` waits until it is used.)  In the note's order, what is left: the point that brings stored work up to date
   (begun: `upkeep/tasks`, terrain and ascent, the climbs and their names, the names of the rides (a landmark made or
   deleted names the rides through it again; `--rename` gone); next the impulses, and `importer/after` shrunk to the
   selections, the five steps of dev/values.md; replacing `prepare` and the `ensure*` calls); 3c the sections `impulse`
   and `zones` (`ff`), then `users --edit --sections NAME...` and `--clear-sections`; 3d the statistics (B), as values,
   with the shape of an activity (`names/shape.nim` computes the kind, the furthest distance, the turning point and the
   retrace shares from the points: values, on demand first; first check what the naming needs); 3e best times over fixed
   distances (C), cached values of one item (the distance), with their ranks (E), reusing `segments/ranks` if the shapes allow.
4. **Segments** (dev/summary.md, part D; dev/segments.md, step 4).  4a the segment frames (`efforts`, `gates`) move from
   `climbs` to `segments`, asking `segments/kinds` (small, can come earlier); 4b **long climbs found whole**, a kind of
   segment (climb detection splits long climbs such as Camino a Farellones: dev/HISTORY.md, 2026-11-17), segments made
   by hand with `nch segments`, `nch landmarks` editable (below), and the one rule for `nch landmarks` and `nch users`
   (move each above its table's owner, removing `names/rides` and `user/has`, or keep both); **the cache manifest**; 4c
   the related items below: `nch climbs` simpler and more, its last line with totals, the selection's style there,
   efforts inheriting their activity's tags, the unique index on `effort`, and the activity of a climb's best effort;
   detected segments (Strava's sense) designed only.

## Independent, any time

* **Compact output for `nch activities` and `nch climbs`, as `nch summary` has** (the author, 2026-12-07): a form that
  fits a narrow window, as a summary's sections offer one (`<tc ...>`: no headings, a space between columns).
* **The start time, and what `--names` searches** (decided with the author, 2026-12-07; not begun):
  * `--starts TIME...` is when a ride started, and `--after`, `--before` and `--dates` go.  A date or a time written to
    a precision means that whole stretch: `2025` the year, `2025-11` the month, `2000-01-01` the day,
    `2000-01-01T01:23` (or `'2000-01-01 01:23'`) the minute, `...:45` the second.  `a..b` from the start of `a` to the end
    of `b`; `a..` and `..b` open.  A time of day alone (`14:00..`, `06:00..09:00`) is that time on any day.  The values
    of each kind (dates, times of day) are joined with "or", the two kinds with "and"; several half-ranges are allowed.
    No `latest`/`previous` until there is a use.  Read in the machine's zone, with a warning when a ride's own zone
    would change the answer.
  * `..` in every range (`--distance 50km..`, `--climb-time ... ..1h50m`), not `-`.
  * `--names TEXT...` searches the text as shown, "Place / Name" (so `--names "/ lo barnechea"` is the name alone);
    `none` is a ride with no name; `latest`/`previous` the same shown text.  The text filter of the start place goes.
  * **no ids anywhere** (the author): a whole number is no longer a ride's id in `--names`, nor a climb's in `nch climbs
    --names` or `--climbs`.  Ids are internal: sweep what is shown too (a message listing climbs by id, a page's
    popups), with a guard test where one can be written.
* **`--select` with nothing found empties the selection** (2026-12-06): (a) refuse, keep the selection, say so and exit 1
  (recommended), or (b) keep it and say the selection is now empty.
* **An import that adds nothing leaves the selections alone** (decided by the author, 2026-12-07): today it replaces
  both (activities, climbs) with nothing.
* **The screen and the log, and "done"** (the author, 2026-12-06): what a command says on the screen and what it
  writes to the log are separate calls, kept in step by hand (`nch import` logs each step's line with `g.log.log`, then
  shows it with `g.done`), and whether a "done:" line is logged depends on the command.  The line itself has one form
  (`g.done`, `core/globals.nim`; lists through `listDone`, `ui/vocabulary.nim`), but which commands end with one is
  convention: `nch packages` does for its list, not for `PACKAGE`, `--points` or `--point`.  The guard test ("every list
  command ends with it", `tests/library/ui/test_vocabulary.nim`) names six commands by hand, so a new list is not
  caught.  To discuss: `g.done` logging too (one call for both); which commands end with "done:" (every list and every
  change?), and a test that finds them rather than naming them.
* **Plot frames name theme styles, not colours** (`#d62728`: "everything a person reads is in the theme", applied to
  frames; the sixth review's plan, "alongside").
* **`calendar/days`** (a view's point that names the activities in its summary, one contributor): when the calendar is
  next touched, either each subject's frame says which days to draw plain, or accept that days are days of activity.

* **Themes: the ties** (dev/themes.md, built 2026-12-04): make `alt` change the background if that looks better; and once
  the log (`nch log theme`) has shown which ties happen, a test that the built-in themes draw those stacks without one.

* **A spike in the speed at the start of an activity** (the author, 2026-11-30, the walk of 2024-04-07): probably GPS
  (the device's speed from GPS before its fix settles).  Look at the records, and whether `channels` should drop or the
  plot mark the first readings, as the cadence's doublings are undone.
* **Steps: drop the runs at exactly 120** (the author, 2026-11-30): on the plot of steps, contiguous readings of exactly
  120 with a gap (no readings) on at least one side look false; filtering them out might help.  Beside the undoing of
  the doublings (`channels/cadence.nim`, `undoubled`).  First look at examples together: how long a gap and how long a
  run.
* **The plot's wheel scrolls the page outside a chart** (the author, 2026-11-30): over a chart the wheel zooms, as now;
  when a turn of the wheel starts outside every chart (between panels, the list of rides) it scrolls the page.  The
  listener is on the panels' container (`plot/page.html`, "The wheel zooms every panel ..."), so it catches the wheel
  everywhere there: zoom only when the pointer is over a chart, and keep a turn that started outside one a scroll, even
  as it passes over a chart.
* **Pace on the plot of an activity** (the author, 2026-11-30): min/km beside the speed, for runs and walks especially.
  Options to weigh: a frame of its own (`pace`, a panel), or on the speed's panel with a second scale on the right (the
  page draws one y axis a panel now); pace is the inverse of speed, so standing still is infinite: say how it is drawn
  (a gap, or capped).
* **The plot and the map together** (the author, 2026-11-30): either tie them (the plot's cursor shown on the map, and
  perhaps the reverse: dev/plot-activity.md, "not now: the plot's cursor linked to the map", says how: `BroadcastChannel`
  between the pages, and a frame with the full track and its times), or a slider of progress on the map (a marker along the
  ride as it is moved).  To look at with the author.
* **The map: a box for each ride, as on the plot** (the author, 2026-11-26): the page lists the selected activities with a
  box each (as `nch plot activity` does, dev/plot-activity.md), and only the ticked rides are drawn.  First tidy the plot's
  page, so that the list of rides to tick is one piece the two pages share.  The author (2026-11-26): the plot's page is
  ugly; its controls should float over the plot and hide or expand; much more to work out, with the author, before it
  starts.
* **A FIT file cut off at its end is imported, up to where it stops** (the author, 2026-11-25; best just after step 2c
  above, as a change to the FIT reader alone).  Now any truncated file fails
  as a whole (decided early: dev/HISTORY.md, "a truncated or corrupt FIT file fails as a whole").  A device that stops
  mid-ride (a flat battery) leaves a file whose header says no size (data size 0), with no checksum, cut off in the middle
  of its last message: `../choochoo/data/test/source/other/2018-04-15-09-18-20.fit` (an Edge 1030: 712,012 good bytes,
  then 9 of an 11-byte record) and `other/2018-02-24-10-04-10.fit`.  The tokenizer already yields every token before the
  error.  Proposed (b): when the damage is only at the end (a definition or data message cut short, nothing after it),
  drop it with a warning ("the file ends in the middle of a message: the last N bytes are dropped") and import the rest;
  damage inside a file still fails it whole; general repair stays out of scope.  The fuzz tests keep a damaged file from
  reaching a Defect.
* **Editable objects** (the author's idea and the design agreed 2026-11-22: `dev/editable-objects.md`): the `editable`
    package, built 2026-11-23 with models its first user (`nch ff`).  Left: `landmarks` (gains `--edit`, delete of what
    is listed, and the first filters beyond `--names`: places and ranges with units) and `users` (the hooks: one default
    user, a new FTHR); if the declaration has to bend for them, it is wrong.
* **The fourth review's plan** (dev/REVIEW.md, section 5; findings in `dev/review-4/`).  Done: step 1 (robustness),
    step 2 (the other bugs) and step 3 (parse at the edge, with units in input: 2026-11-22).  Next: the output helpers, one fact, sentinels, dead code (section 3).
* **A1: all output through `~"..."`: done** (2026-11-22; dev/REVIEW.md, section 4).  The drawer no longer reads backticks;
    help texts, parse problems, usages, messages and the importer's and namers' lines are `Line`s.  Left, small:
    * the frames' `summary` (map, calendar, climbs, activities: `MapFrame`, `CalendarFrame`) is text, also put in the page's
      JSON; its few backticks (`climbs/mapframes.nim`) are shown as they are (not coloured) until it is a `Line`;
    * `climbs/mapframes.nim:128`, `climbs/imported.nim`, `importer/failure` and similar helpers build strings with backticks
      for the log or for `ImportReport.text`: check on a terminal that nothing shows a backtick that should be a style;
    * the string versions of `failure`, `warn`, `usageError` and `sayDeleted` stay: they take text that is only known at run
      time (an exception's message), which is one colour.
* **Tags** (the author's `dev/tags.md`, with what was decided below it).  Step 1 done (2026-11-23: the `tags` package,
    its table, what a tag is, matching, the `tag` style) and step 2 (`--tags` of `activities`, a criterion of its own:
    `activities` depends on `tags`, which is below it; the tags shown with `-v`, in a column) and step 3 (the sport as a tag at
    import, `sport:cycling:road`; `--sports` and `--sub-sports` gone, `--tags` completes the user's tags) and step 4 (import paths with templates: `{name}`, `{}`, `*`; a template may end at a
    directory, `~/fit/bike/{bike}`; tags only for files imported the first time) and step 5 (`nch tags`).  Left:
    6. later, with `nch efforts`: efforts inherit their activity's tags.
* **`nch climbs`: simpler, and more** (step 4c above; the author, 2026-11-20): simplified (the list mixes the selected and the
  not-selected: the best of all attempts beside the best of the selected ones, a rank of the selected among all) and
  extended (the best and the most recent attempts).  To design with the author.
* **The last line of `nch climbs` with totals** (the author, 2026-11-20): "done: 3 of 184 climbs" could go on as the
  activities' does, with the length and the gain of the climbs listed.
* **The selection's style in `nch climbs`**: the `-v` attempts of selected rides have it (done); left, the latest/rank cells
  when the latest attempt is of a selected ride, once display step 6 has said what `nch climbs` lists.  The author also asked
  whether "the selection chooses the climbs, never the attempts" is right; it is built that way.
* **A unique index on `effort`** (the review of 2026-11-14, an aside; low priority): working out an activity's climbs again (after its
  `climbs_done` row was deleted by hand) doubled its efforts.  No normal path is known to do that; worth an index if one can.

## Larger, not scheduled

* **Arrays: what is left.**  Built and measured (2026-11-13, dev/HISTORY.md "The arrays"): the cleaning, the arrays and every reader;
   `coords` and `heartrate` are gone.  Left: (c) a **simpler
   `route`**, also stored as a single connected line beside the multi-part one, for the uses where segmentation does not matter (21% of
   routes have several parts and SpatiaLite's resampling returns NULL for them; dev/HISTORY.md, 2026-11-11); (d) the stretches the
   cleaning splits are extra parts of the route: look at one on the map.
* **The display architecture** (live views, subjects, frames; designed 2026-11-14): `dev/display-arch/plan.md` has the steps, each one done
    only with the author's approval; it replaces the old "Addresses, what is left" (wrapper page, climbs as a layer, the plot command) and
    "`map` criteria of its own".  Steps 0 to 3 and 3c (the fixes from the review, `dev/display-arch/review-after-step-3-findings.md`) are done; step 4 decided no caching and step 5 done (2026-11-16); 6a done (providers draw their frames, D7); 6 done (the climbs subject, 2026-11-18: D8 to D10); next: 7 (FF statistics, after a design note: D5).  (Tab completion of the subject of a view: done 2026-11-30.)
* **Each ride's own time zone** (the author, 2026-11-26): from where it was (the date and the positions), not from the
  device (`utc_offset_s` is gone: 2026-11-26).  Needs a source of time-zone boundaries:
  look for one first (licence, size, whether SpatiaLite can query it).  Now every time is shown in the user's zone.
* **Large countries and `ensureCells`** (low priority; idea, measured 2026-11-11 on Chile only): a batch of new cells
  unzips and parses the whole country file (Chile: 75-140 ms per batch, 2 s for the whole country; `countriesOfCell` 0.15 ms
  per cell, `missingCells` under 1 ms, both fine).  A cell already loaded is never read again (`coverage`).  The cost is
  batches times file size, so it would only matter for a large file (US about 2 M rows, Russia) with rides scattered over
  many areas; not timed yet.  If it ever does: (a) split the file once per country into one indexed file, rows grouped by
  cell with a table of offsets (recommended; one pass, no partial states); or (b) the author's idea, a quadrant tree
  written to the cache, each read of a cell splitting its file into four around the cell and keeping the smaller files
  (a spatial index built lazily; more generated files to name, make safe against a crash, and delete with `nch cache`).
  Time the largest country first.

## Left on purpose

* **Susceptible climbs: left as they are, on purpose** (decided 2026-11-12; evidence in dev/HISTORY.md "Gates have no direction").  `overPaths`
   now pairs the crossings closest to the climb's length first, which is good enough: of 4,493 efforts 4,411 are right
   (`tools/gatetruth.nim truth`), 28 start late, 33 finish early, 21 are mostly off the line.  The rest are on the **17 of 183 climbs
   whose gate meets the climb's own line elsewhere** (`gatetruth susceptible`; 398 efforts; climbs 62, 147, 144, 145, 172, 118, 155 ...),
   and a direction rule is not safe on them (climb 145's finish sits on a fold).  Not worth more until a user cares enough about a
   climb or an attempt to push for something better, and has an opinion about how: the ideas are to report such climbs in
   `nch climbs`, retire them for a longer nearby climb with clean ends, move or narrow their gates, match the sequence of curves,
   or require progress along the climb (`gatetruth` already does that, for judging).  Look at examples with
   `nch map --frames routes efforts gates`.
* **Left on purpose from the review** (dev/REVIEW.md; each with its reason):
   * the authorizer's **`caller` ""** (`db/access.nim`: code outside the packages is not checked): by design, though it is not in the
     types;

## Ideas, unordered

* **Lines for the calendar** (the author, 2026-11-20): `nch calendar` drawn with lines, as the tables are (a rule under
  the weekday names, lines between the month, the days and the year?).  To look at with the author.
* **The log**: level filtering (`--level warn`); the `saved` word is green for every use (low priority).
* **The map**: labels, a legend, landmarks on the map, style rules by
  property (colour by sport or year).
* **`nch map locations`** (the author, 2026-12-03): the places on a map, as a subject of their own (the landmarks with
  their circles, perhaps the GeoNames features loaded); came up while placing a landmark by hand ("Yerba Loca").
* **`ff`**: a form column (fitness minus fatigue).
* **More climb features**: the elevation profile of a climb, the lead/lag comparison, the near-miss report, `exclude`, a way to retire many climbs
  (auto-retire of duplicates was tried and dropped: it retired long climbs into shorter near copies).
* **The activity of a climb's best effort** (step 4c above; the author, 2026-12-03): find the activity with the top-ranked effort on a
  given climb (to select it, see it in the summary or on the map).  `nch activities --climbs NAME` already finds the rides
  that went up it; what is missing is ordering or limiting them by their time on it (a sort key, `--sort climb-time`
  with `--first 1`?, or from `nch climbs`, whose verbose rows list the attempts).  To discuss.
* **Per-sport threshold heart rate and models**, if wanted.
* **Versions** (dev/HISTORY.md, Task 11): when the version number changes; tie it to releases and the end of squashing.
* **Tab completion**: zsh (`--install-completion zsh`: its own directory and mechanism), if wanted; `--edit NAME` for the other plural
  commands, and a `--model` of `map`, if they gain them (completion follows the specs).
* **Inspecting positions on the map** (dev/CLEANING.md, "Related"): the time of a position on hover, or a layer of the raw
  positions; smoothing (`smooth_rounds`) only on cleaned data; places of bad reception (faults per cell, from cleaning) as a
  layer or a list, never an input to cleaning.
* **Triggers are not checked by the access model** (the review of 2026-11-14, finding 9; low priority): the authorizer skips every
  statement inside a trigger, so a trigger in a package's fragment could write any table.  Audit the triggers of `climbs` and `ff`,
  or check a trigger's writes against the package that made it (the `tv_` counters belong to `db`).

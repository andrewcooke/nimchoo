# TODO

Open work only, in the order agreed with the author (2026-11-30): close what is half done, then the foundations the new
ideas need, a whole-system review, then the summary and its parts.  Finished work is in git and in dev/HISTORY.md (with the
reasoning behind decisions); the reviews are in dev/REVIEW.md (the fourth on top, the others as appendices C, B and A).
When something here is done, delete it (in the same commit).  Design steps are discussed with the author before they start.

## 1. Close what is half done

* **Tests that depend on timing fail now and then under load** (2026-11-18): `tests/util/child/test_child.nim` ("three children
  that take 0.5 s each take about 0.5 s together": 1.36 s against 1.3 s) and `tests/download/test_fetch.nim` (the spinner's
  thread drew one frame, not two).  Each passed when run again.  Give them more slack, or measure what they mean another way: more likely now, as the
  tests run in 12 shards at once (2026-11-30).
* **A ride's altitude: the device's and a terrain model's, blended** (dev/terrain.md, designed 2026-11-28).
   The device's altitude glitches (settling at switch-on, swings in mid-ride) make false climbs, as in the flat part of
   Providencia; one altitude for climbs and the plot: the terrain (SRTM, AWS Terrain Tiles) above about 100 m of
   distance, the device below.  Step 1 (the source's licence, the sea) done 2026-11-28; step 2 (the `altitude` package)
   2026-11-30; step 3 (the climbs and the plot on it, the climbs rebuilt) 2026-11-30; next: step 4, choose σ (and look
   at the climbs that went: dev/terrain.md, step 3).
* **A table is measured as it is drawn** (asked 2026-11-26).  Without colour (a pipe, `NO_COLOR`) a `code` span is drawn
  with its backticks (`line.plainText`), but `line.width` does not count them, so `ruled` puts each code cell two columns
  out (`nch packages | less`, `nch --config`'s variables); `core/line.nim` says this was decided not to matter
  (2026-11-20), and the author now wants it fixed.  The width a line takes depends on whether colour is on, which `ruled`
  is not told: give it that (a flag, or a measuring function from `Globals`) and use the same one where a usage is laid
  out (`util/args/usage.nim`: check which way it measures now), with a test that lays out a table both ways and checks the
  columns line up in what is drawn.
  (From "consistency" (proposed 2026-11-20): the presentation grew by many small requests, so similar things differ
  between commands; A (cut what exists for one view) done 2026-11-26; B is to make what is left share one helper each,
  each with a test that refuses the next instance; C is to write the visual rules down in one place.)

## 2. Foundations the new ideas need

1. **The command line parser: what is allowed is declared, not checked by hand** (the author, 2026-11-30: the parser is too
   accepting, again).  Now each command's `Raw` takes any option, and a hand-written step turns it into the params (a
   variant on the action), checking the combinations it thinks of; one it forgets is silently ignored (`--stop` with a
   subject; a repeated single-value option keeps the last).  No library fits (std/parseopt only splits words; cligen,
   nim-argparse and docopt have none of our styled help, completion, units or variant params).  Options: (A) relations in
   the spec (`exclusive`, `requires`, at most once); (B, recommended) **modes in the spec**: each command declares its modes
   (the variants it has: serve, `--file`, `--worker`, `--stop`; list, edit, delete ...), each with the options it takes and
   how many positionals; the parser finds the mode and refuses what it does not list (forgetting is an error, not
   silence), single-value options at most once, and the usage and completion say what goes with each mode; (C) only the
   generic rules.  **B chosen** (the author, 2026-11-30), for later: more pressing work first.  First a design note with two commands (a view and `climbs`), agreed before the others are converted.
2. **The summary's part A: the selection in an explicit order, and items by position** (`dev/summary.md`, part A): it
   settles the words (`[0]` in place of `latest`, the ends of an order in place of `--newest`/`--oldest`) that what follows
   uses, and the summary pages in that order.

## 3. A whole-system review

In a fresh session (CLAUDE.md: at milestones; the fourth was 2026-11-20).  Since then: the terrain and the altitude
blend, the tests in parallel, completion of positionals, each view's default subject, the cadence's correction.

## 4. The summary, and what it needs

1. **A text summary of an activity, and what it needs** (the author, 2026-11-30: `dev/summary.md`, the ideas sorted,
   not designed).  Parts: (A) the selection in an explicit order, items by position (`[0]` in place of `latest`, words
   that assume less about time); (B) statistics of each activity (the total climb, ...); (C) best times over fixed
   distances (50 km ...); (D) segments beyond climbs; (E) rankings: all time, this year, the last 12 months, and the one it had when it happened; (F) the view
   itself (`summary`?), one activity at a time, the keys moving through the selection, its sections contributed by the
   packages.  Suggested order: A, F with what exists, B, C and E, D.  Questions in the note.
   After A (above): the view with what exists, then the statistics (B; "the shape of an activity stored at import" belongs
   there), best times over distances with their rankings (C, E), then segments (D), with what goes with them:
2. **The shape of an activity stored at import** (idea): `names/shape.nim` computes the kind, the furthest distance, the
  turning point and the retrace shares in Nim from the points; storing them as columns of the activity when it is imported
  would make them queryable in SQL, without SQL ever needing the points (it is faster in Nim, dev/HISTORY.md, 2026-11-11).
  Not designed: check first what the naming needs and whether the stored name is enough.
3. **The `sectors` package** (it should find long climbs such as Camino a Farellones, which climb detection splits: dev/HISTORY.md,
   2026-11-17); **the cache manifest**.
4. **With the segments**, the related items: `nch climbs` simpler and more, the last line of `nch climbs` with totals, the
   selection's style in `nch climbs` (under "independent" below), efforts inheriting their activity's tags (step 6 of
   tags, below), and a unique index on `effort` (below).

## Independent, any time

* **A spike in the speed at the start of an activity** (the author, 2026-11-30, the walk of 2024-04-07): probably GPS
  (the device's speed from GPS before its fix settles).  Look at the records, and whether `channels` should drop or the
  plot mark the first readings, as the cadence's doublings are undone.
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
* **A FIT file cut off at its end is imported, up to where it stops** (the author, 2026-11-25).  Now any truncated file fails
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
* **`nch climbs`: simpler, and more** (the author, 2026-11-20): simplified (the list mixes the selected and the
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
   `coords` and `heartrate` are gone.  Left: (b) a **landmark for Cerro San Cristóbal** (`nch landmarks --add "Cerro San Cristóbal" --at
   -33.4253,-70.6331`), so the 98 rides over it are named after it (dev/NAMING.md says why a landmark and not a rule); the rides
   already named are named again by `nch activities --all --rename`; (c) a **simpler
   `route`**, also stored as a single connected line beside the multi-part one, for the uses where segmentation does not matter (21% of
   routes have several parts and SpatiaLite's resampling returns NULL for them; dev/HISTORY.md, 2026-11-11); (d) the stretches the
   cleaning splits are extra `segment` rows: look at one on the map.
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
* **`nch packages --points`** is hard to understand (the author, 2026-11-17).  Since 2026-11-18 it is a ruled table (point,
  defined by, added to by, what it is; the types and priorities are in `nch packages NAME`); the author is going through the
  packages soon and may change it again.
* **The log**: level filtering (`--level warn`); the `saved` word is green for every use (low priority).
* **The map**: labels, a legend, landmarks on the map, style rules by
  property (colour by sport or year).
* **`ff`**: a form column (fitness minus fatigue).
* **More climb features**: the elevation profile of a climb, the lead/lag comparison, the near-miss report, `exclude`, a way to retire many climbs
  (auto-retire of duplicates was tried and dropped: it retired long climbs into shorter near copies).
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


Please do a critical review of the structure of nimchoo: the packages,
their dependencies, the extension points, and where commands live. I
want to know whether the structure helps or hurts real changes, and
what would be better. I don't want a description of it.

Work from the code, not from the program's description of itself. Read
CLAUDE.md, dev/PACKAGES.md and the package.nim of each package, then
the code where you need it.

Test the structure against these changes. For each, plan it concretely
enough to name the files and packages touched, any new extension
points, and what gets in the way. Don't implement anything.

1. Support for a power meter: normalised power, power zones, ff impulses from power.
2. A second output for an existing view: plots drawn as ASCII in the terminal.
3. A second file format beside FIT (GPX).

Most of this text was written by Claude, but I (Andrew, user) am
commenting directly in this paragraph - what i like about the current
approach is the separation of conerns; that a display package doesn't
know about the difference between heart rates and altitude, for
example.  But the cost is a huge number of callbacks that are - for me
- opaque and difficult to navigate.

Then say what the friction has in common. Rank the problems by how
much they cost, each with its evidence: file paths and the change that
hits it. For the worst ones, give two or three alternatives and a
recommendation. "Merge packages" and "move commands" are allowed
answers, and so is "this is fine".

Keep the strict separation of types: a view such as map or plot must
know nothing of a domain type such as activities or ff. If a better
structure would weaken that, say so explicitly.

dev/structure-kinds.md is an earlier analysis from another
session. Read it only after you've formed your own view, and say where
you disagree.

This is review only. Change nothing, and append the result to
dev/structure-critique.md.

---

# The review (Claude, 2026-12-06)

Formed from CLAUDE.md, dev/PACKAGES.md, every `package.nim` and the code below; `dev/structure-kinds.md` was read after
(where I disagree: the last section).

**Amended the same day**, after the author said what `segments` is for: segments will also be found automatically,
from the sections that activities have in common (segments as Strava uses the word).  That is why `segments` is apart
from `climbs`.  So `segments/kinds` will have a second contributor, the merge proposed first is withdrawn, and the
segment frames of the map, which are in `climbs`, are a new problem (8).

## In short

The structure is right where the views meet the domain, and wrong where words cross a boundary.  The view points carry
plain data (`PlotFrame` gives `Series`), and a new output for a view costs one package and touches no contributor.  The
costs are in four other places.  The import contract is written in FIT's words.  An activity's derived values have no
home.  The training model is shaped by heart rate from the schema up.  And the wiring is hard to follow, mostly where a
point has one contributor or a contribution is a procedure that could have been data.  None of this calls for merging
packages wholesale or moving every command to the top.

## The three changes

### 1. A power meter: normalised power, power zones, impulses from power

Power is already stored (`channels/kinds.nim`, `chPower`) and already plotted (`activities/activityframes.nim`,
`makers`).  What is left:

* **A `power` package** (depends `channels`, `importer`, `user`, `db`, `summary`):
  * `np.nim`: normalised power, pure: the 30 s rolling mean over each stretch (`importer/stretch`), then the fourth-power mean.
  * `001-schema.sql`: `activity_power(activity_id, np_w, mean_w, work_kj)`.
  * `imported.nim`: contributes to `importer/after`.  It sees only the new activities, so what is already in the
    database waits for a rebuild, or for a third copy of the "worked out on demand" machinery (`climbs/work.nim`,
    `ff/impulses.ensure*`).
  * `summarysection.nim`: NP, mean, and time in each power zone.
  * `criterion.nim`: to `activities/criteria`, if rides are to be picked by power.
* **The threshold and the zones go in `user`.**  FTP and power zones go into `user_profile` (`user/002-power.sql`), set
  by `nch users --ftp` (`user/params.nim`, `user/command.nim`).  `user/zones.nim` holds `Heart`, which becomes a
  threshold of either measure.  There is no other place for them: `nch users` is in `user`, and nothing above can add
  an option to it.
* **`ff` is shaped by heart rate in six places.**
  * `ff/impulses.nim`: `readings` reads `chHeartRate`, and the SQL of `missing` names it.
  * `ff/calc.nim`: `ceilingPct` is a percentage of the threshold heart rate, and the zone comes from `Heart`.
  * `ff/001-schema.sql`: the trigger `impulse_heart_changed` lists the heart columns of `user_profile`.
  * `ff_model`: has no source.
  * The change: `ff/002-source.sql` (`source` on `ff_model`, a trigger for the power columns), plus `models.nim`,
    `params.nim` and `command.nim` (`--source`).  `ff` needs nothing of the `power` package: the channel and the
    threshold are enough.  `calc.nim` already works from a series of zones, so the arithmetic stays.
* **`activities` is edited to sort or list by NP.**  Its sort keys are a fixed list (`activities/sorting.nim`), and so
  are its columns (`activities/table.nim`).  So `activities` gains a dependency on `power`, or a new point is made.

Packages touched: a new one, plus `user`, `ff` and `activities`.  New points: none needed; one wanted (problem 3).

### 2. Plots as ASCII in the terminal

* `plot/params.nim`: a mode `--text` beside `webModes` (dev/parser.md).
* `plot/text.nim`, new and pure: a list of `PlotData` becomes `seq[Line]`.  Lines are drawn in braille or block cells,
  bars as columns, rules as ticks on the x axis, and the axes are labelled with each frame's `unit`.
* `plot/command.nim`: the frames are made as `makeFrames` makes them, kept as `PlotData` rather than CSV, and shown.
  `runView` is skipped.
* `ui/*.theme` and `core/line.nim`: styles for the series.

No contributor is touched, which shows the presentation points work.  What gets in the way:

* The frames carry the web page's look.  `RuleStyle.colour` is `"#d62728"` (`activities/activityframes.nim`,
  `breakStyles`), and `LineStyle.opacity`, `fadeToS`, `alone` and `several` are about a page where rides are ticked.
  The terminal must ignore them or translate them.  The colours also break "everything a person reads is in the theme".
* `axActivity` frames expect a page that ticks rides, so the text output needs its own rule for which rides (the first
  selected, or `--activity N`).

The map is the counter-example: its frames ship Leaflet code from the domain packages (`activities/map-routes.js`,
`map-heat.js`; `climbs/map-climbs.js`, `map-efforts.js`, `map-gates.js`).  A second map output would touch every
contributor.

### 3. GPX beside FIT

* **A `gpx` package**: `std/parsexml`; `trkpt` with `time`, `ele` and the Garmin `TrackPointExtension` (hr, cad, power,
  atemp); `<type>` for the sport.
* **The type it must produce is inside the FIT reader.**  `ActivityData`, `TimerSegment` and the cleaning rules are in
  `importer/extract.nim`, which begins "Activities from a FIT file" and imports `fit/model`, `fit/reader` and
  `fit/records`.  `gpx` cannot sit below the importer and make an `importer` type.  Either the neutral half of
  `extract.nim` (sorting and de-duplicating, `distanceOf`, `parts`, `breaksOf`) moves down to a package both readers
  use, or `gpx` sits above the importer and reaches back down through a new point.
* **The readings are named in FIT's words.**  `Samples` is keyed by FIT field names (`importer/channel.nim`), and
  `channels/kinds.nim` lists them (`fields: @["enhanced_speed", "speed"]`).  `ImportStep.channels` asks for FIT field
  names.  A GPX reader would have to invent FIT names for its heart rate.  The importer cannot name a channel any other
  way, because `ChannelKind` is in `channels`, above it.
* **The sport is in FIT's words too.**  `StepInput.sport` is "the FIT profile's names", and `tags/sport.nim` makes tags
  from them.
* **The importer is FIT in its plumbing:**
  * `importer/walk.nim`: only `.fit` files are found.
  * `importer/batch.nim`: says "no .fit files found".
  * `importer/pool.nim`: each worker loads the FIT profile.
  * `decodeFile`: takes a `Profile`.
  * `nch import`'s help.
* **GPX has no timer events**, so it has no manual, carried or pause breaks (`stretch.nim`), and the ride is one stretch
  (ff's impulses are made per stretch).  That is acceptable, but it should be decided, not inherited.
* **`fit/time` is the time library of 37 imports.**  The calendar, a view, depends on `fit` for it
  (`calendar/package.nim`).

Packages touched: a new one, plus `importer` (about 8 files), `channels`, `tags` and `fit`, and a new package for the
neutral record.  The plan is not hard to make.  The cost is that the contract was never neutral.

## What the friction has in common

Packages are arranged by **who may call whom**: a DAG, checked by the build.  The costs come from something else:
**who owns the words that cross a boundary**.  It costs most in four cases:

* the readings, owned by FIT;
* the thresholds, owned by heart rate;
* the activity's values, owned by a fixed list in `activities`;
* the look of a frame, owned by the web page.

Where a shared word is low in the DAG and is plain data (`Series`, a calendar's instants), a change is cheap.  Where it
belongs to one implementation, each new case edits that implementation or adds a callback to get round it.

The author's complaint, many opaque callbacks, is the same thing seen from the reader's side.  A callback costs a
reader most when:

* (a) it has one contributor, so the indirection buys nothing;
* (b) it is a procedure where a value would do;
* (c) it is put together in two levels, so nothing names it where it is used.

## The problems, by cost

1. **The import contract is FIT's** (change 3; also any new channel).  The evidence is in change 3:
   `importer/channel.nim` (`Samples`, `StepInput.sport`), `importer/extract.nim`, `channels/kinds.nim` (`fields`),
   `tags/sport.nim`, `importer/walk.nim`, `pool.nim` and `batch.nim`.  Cost: a second format means taking the importer
   apart.  It is the one pipeline point whose contract is not neutral, and every package that writes at import is
   built on it.

2. **The wiring cannot be followed from where it is used** (every change; the author's complaint).
   * The path from `nch plot activity` to a heart-rate series goes through:
     * `plot/command.choose`;
     * `g.extensions.get(plotFramePoint)`;
     * the registry;
     * `activities/package.nim` (`contributions`, which joins nine sub-procs);
     * `activityframes.contributions`;
     * `makers`;
     * `channelMaker`;
     * `channels/stored`.

     No text on that path names its next step, so it can only be followed with grep.
   * `nch packages --points` says which package contributes, not which file or proc.
   * The points carry about 18 kinds of procedure, across 14 points.  Most are named types (`MakePlot`,
     `MakeActivityPlot`, `MakeFrame`, `MakeCalendar`, `ReadSection`, `Prepare`, `PickList`, `DescribeKind`); a few are
     fields written inline (`ImportStep.write`, `AfterImport.run`, those of `names/rides` and `user/has`).  Some of
     the records they sit in have 8 to 12 fields (`PlotFrame`, `MapFrame`).  (First written here as "23 exported
     proc-typed fields": that count mixed in downloads, editing, the web view and keys, and left out the named types;
     corrected 2026-12-06, `dev/redesign-critique.md` point 1.)
   * The summary passes `Extensions` into a section, which reads a point of its own, so `summary` → `segments` →
     `segments/kinds` → `climbs` is three hops to know what one line of the summary says.

3. **An activity's derived values have no home** (change 1).
   * Distance, active time and elapsed time are in `importer`.
   * The impulse is in `ff`, shown by `activities/plotframes.nim` and `calendarframe.nim` (so `activities` depends
     on `ff`).
   * Climbs are in `climbs`, which reaches into `activities` through `activities/criteria`.
   * NP would be another.
   * `activities` owns no table but depends on 23 packages and makes 19 contributions, and its sort keys and columns
     are closed lists.
   * The "work it out on demand" step is written three ways: `climbs/work.nim`; ff's `ensureFirst`/`ensureSelected`,
     passed as `prepare` in four frames; and `afterImport` for new rides only.
   * dev/PACKAGES.md deferred "on-demand activity work" until something needed it.  Two things need it, and power
     would be the third.
   * The detection of segments will be a fourth, of another shape.  It runs over all of a user's activities, and a new
     ride can change segments that already exist.  It is not a value of one activity.

4. **The training model is shaped by heart rate** (change 1):
   * `user/zones.nim` (`Heart`);
   * the columns of `user_profile`;
   * the trigger in `ff/001-schema.sql`;
   * `ff/calc.nim` (`ceilingPct`, the zones);
   * the SQL of `ff/impulses.nim`.

   This is mostly naming and one column, not structure.  The structural part is small: thresholds can only live in
   `user`, because only `user` can add options to `nch users`.

5. **Points with one contributor**: `activities/criteria` (climbs), `names/rides` (activities), `user/has` (importer)
   and `calendar/days` (activities).
   * Four of fourteen.  They exist because a command lives below what it needs.  (`segments/kinds` has one contributor
     today, but the detected segments will be a second: it is an open variant, not a reach-up.)
   * `names/rides` asserts that there is exactly one contributor when it is called.
   * `calendar/days` is a view's point described as "(the activities)": the view half-knows the domain.

6. **Domain packages choose the view's look** (change 2, and any second map output).
   * The map side: Leaflet scripts in `activities` and `climbs`.
   * The plot side: hex colours and page behaviour in plot frames.
   * The rule "a view knows nothing of a domain type" holds, but the reverse does not: the domain knows the view's
     medium.

7. **`fit/time` is in the wrong package.**  Cheap to fix, and part of problem 1.

8. **The segment frames of the map are in `climbs`** (the detected segments).  Nothing costs anything until detection
   is started; then this ranks next to problem 3.
   * `climbs/mapframes.nim` contributes `efforts` and `gates` to the map of the activities.  Both read only
     `climbTables`, and they ship `climbs/map-efforts.js` and `climbs/map-gates.js`.
   * An effort on a segment and the gates at its ends are not ideas of climbs.  The summary already splits this
     correctly: the efforts section is in `segments/summarysection.nim`, and it asks each kind through `segments/kinds`
     how to describe its segments.  The map does not.
   * As it is, the detected segments would copy both frames and both scripts.
   * The same question applies to `climbs/attempts.nim` and the ranks (`segments/ranks.nim` is already in `segments`):
     how much of them is generic is not checked here.

## Alternatives for the worst

### Problem 1: the import contract

* **A. A neutral record, below the importer (recommended).**  A package (`ride`, say) holds:
  * the time type (from `fit/time`);
  * `Coord`;
  * the reading vocabulary (`ChannelKind`, its unit and title, moved down from `channels/kinds.nim`; packing and
    storage stay in `channels`);
  * `ActivityData`, breaks and spans;
  * the neutral rules of `extract.nim`.

  Then:
  * `fit` and `gpx` each turn bytes into `seq[ActivityData]`.  FIT's own knowledge goes into the FIT reader: sessions,
    timer events, `enhanced_speed` before `speed`, the profile.
  * The importer imports both and chooses by the file's extension.
  * `ImportStep.channels` becomes a `set[ChannelKind]`, and the sport becomes a neutral name, with a mapping in each
    reader.

  With two formats a `case` is enough, and there is no new callback.
* **B. As A, with formats as a point** (`importer/formats`: a reader for each extension).  Worth it at three or more
  formats, or if a format is ever a drop-in.  It adds one more callback.
* **C. Turn GPX into FIT-shaped samples inside the importer.**  Least work now, but it makes the leak permanent.  Not
  recommended.

### Problem 2: the wiring

* **A. Say where each contribution is made.**  `contribute` becomes a template that records
  `instantiationInfo`, and `nch packages --points` prints `file:line` and the name of the proc for each contribution.
  Small, and it answers "where does this go" directly.
* **B. One flat list per package.**  `package.nim` names every contribution, one line each
  (`contribute(plotFramePoint, impulseFrame)`), with no sub-`contributions()` procs.  A grep for a point's name then
  finds every contributor in the `package.nim` files.
* **C. Data where a procedure is not needed.**  A contribution whose work is a query becomes SQL text, as
  `activities/criteria` already is.  Candidates: a calendar's instants, `user/has`'s count, sort keys.  A value can be
  read in place; a procedure has to be followed.
* **D. Remove a point with one contributor** (problem 5): move `nch landmarks` to a package of its own above
  `activities`, which removes `names/rides`.  This bends the rule that a plural command goes with its type, for a
  command that needs the top.  `activities/criteria`, `user/has` and `calendar/days` stay, each said to be a reach-up
  in its summary.  (`segments` stays apart from `climbs`: problem 8.)

Recommendation: **A and B now** (they cost little and answer the complaint directly), **C as each frame is next
touched**, and **D for `names/rides`**.

### Problem 3: an activity's values

* **A. A point for per-activity values** (`activities/values`): each a name, a unit, an SQL expression over the
  activity, and optionally a `prepare`.  `activities` makes its sort keys, its range criteria, its optional columns and
  a summary line from them.  The contributors:
  * `importer`: distance, active time, elapsed time;
  * `power`: NP;
  * `ff`: the impulse;
  * `climbs`: a count.

  It is a point with real plurality, its contributions are data (SQL), and the impulse frame could go back to `ff`.
  If `prepare` were part of it, it would also be the one home for "worked out on demand".
* **B. Power inside `activities`.**  `activities` is already the facade, so this adds no point.  But it makes the
  largest package larger, and it brings power into the package that lists rides.
* **C. As things are**: a `power` package, with `activities` edited to import it.  Acceptable for one metric.

Recommendation: **C if power is the only one**; **A as soon as a second value comes** (time in zones, TSS, ...).  This
is the one place where I would add a point rather than remove one.

### Problem 8: the segment frames

* **A. Move them to `segments` (recommended).**  The `efforts` and `gates` frames, and their scripts, move to
  `segments`.  They read `segment` and `effort` for every kind, and ask `segments/kinds` for each kind's name and style
  (a kind adds a colour, or a style key, to what it says).  This is the split the summary already makes.  `climbs`
  keeps the frames that are only about climbs (`climbs`, and the climbs subject's own).
* **B. Each kind draws its own.**  The detected segments copy the frames and scripts of `climbs`.  No change now; two
  copies to keep in step later, against "one fact, one place".
* **C. Wait.**  Do A as the first step of detection, not before.  It is a move with no user to see it, so doing it
  early buys nothing but certainty that it is right.

Recommendation: **A, as the first step of detection (C's timing)**, and look at `attempts.nim` and the ranks then.

### Problems 4, 6 and 7

* **4: this is fine.**  Keep the thresholds in `user`, generalised to a threshold of a measure, and rename `Heart`.
  The alternative, a `physiology` package with its own command, splits `nch users` for no gain.
* **6:** in plot frames, name theme styles instead of hex colours (the theme rule already asks for this), and leave
  ticking (`alone`, `several`) to the page.  Leave the map's scripts as they are, unless a second map output is
  wanted.  If it is, the map must offer primitives (offset lines, labelled points, a heat layer) and the domain
  packages give data only.  That is a large rewrite, and it would make the separation two-way.
* **7: move `fit/time`.**  This is part of 1A.

### What I would not do

* **Merge packages wholesale.**  The view and domain split is earning its keep (change 2).
* **Move every command to the top.**  That would remove two or three reach-ups, at the price of one package that
  imports everything, and that package is what `activities` is already drifting towards.

## Where I disagree with dev/structure-kinds.md

* **"Power meters fit … nothing else edited."**  Not so.
  * Sorting, listing or choosing by NP edits `activities` (closed lists in `sorting.nim` and `table.nim`).
  * Impulses from power edit `ff` in six places and `user` in four.
  * FTP can only go in `user`.

  The points fit power's display, not its data.
* **Three reach-ups of fourteen.**  I count four points with one contributor: its three, and `calendar/days`, which
  names its one contributor in its own summary.  (I first counted `segments/kinds` as well; its "many possible" is
  right, since detected segments are planned.)
* **The priority of A, B and C** (roles, exports, cardinality).  All three add declarations, and they guard against a
  failure that has not happened: a view importing a domain type.  They do nothing about the cost the author named,
  which is reading the wiring.  C is worth taking, as an `exactlyOne` for what remains and the deletion of the unused
  `priority` (`core/extension.nim`).  A and B3 can wait.
* **"The ASCII plot's point would be better in a package of its own."**  Only if the ASCII plot is a command of its own.
  As a second output of `nch plot` it belongs in `plot`, and the point can stay there.
* **"The FIT spine is a separate question."**  It is the most expensive problem found here, not a side issue.  1A also
  settles E (`fit/time`).
* **Agreed:**
  * the presentation points are what keeps the types apart;
  * `activities` is a facade, and the entity-and-components reading of the activity is right;
  * `importer/steps` is the one pipeline point whose contract is not neutral;
  * `fit/time` should move.

## Next, if the author agrees

1. 2A and 2B, the wiring made visible.
2. 1A, the neutral record, needed before any second format.
3. 2D, `names/rides` removed.
4. 3A, values of an activity, when a second value comes.
5. 8A, the segment frames moved to `segments`, as the first step of detecting segments.

Each is a step of its own, and the author decides before any is started.

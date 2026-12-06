# The plan for the next iteration (2026-12-06)

Drawn from the sixth review's notes: `structure-review.md` (the author's questions), `structure-kinds.md` (the
classification), `structure-critique.md` (the critical review), `redesign.md` and `redesign-critique.md` (the redesign
from zero and its opposition), and `kind-splitting.md` (splitting packages along their pgkinds, with its critical review at
the end).  Also drawn from TODO.md.  It is a proposal: each step is discussed and approved before it starts.

## In short

No magic bullet, and no large change is needed.  The critiques agree that the package graph is sound where it matters
most: the views know no domain type, and a new output for a view touches no contributor.  The costs are in a few places.
In some, **a word crosses a boundary in one implementation's terms**: FIT's field names in the import, heart rate in the
training model, hex colours and scripts in frames, a fixed list of an activity's values in `activities`.  In others,
**the wiring cannot be followed from where it is used**.

Splitting packages until each has one pgkind was considered and mostly not taken (`kind-splitting.md`, its review).  The
pgkinds are worth writing down and, where they bite, checking.  But the check needs few splits, and the reach-up points
that the splits would remove are cheaper than the packages that would remove them.  What is kept from it:

* the pgkinds, with one change: a **component** in place of "ingest stage" (below);
* the check, for the rules that matter (libraries, resources, views), **derived from what packages do**;
* the splits that are small or already planned: `time` out of `fit`, the format out of the importer, the segment frames
  into `segments`, naming at import out of the importer (without splitting `names`);
* **each component presents its own data**, with the values point.

The one change of medium size is the neutral ride, which makes the import independent of FIT.  The rest is small: fixes
to the mechanism, documents, a check, and one new extension point for an activity's values.  These sit between the
features TODO already has (the summary's statistics, best times, segments), and several of those features need them.

The order:

1. **See the wiring, and the pgkinds**: small, and aimed at the author's complaint.  It also decides whether anything bigger
   is needed.
2. **The neutral ride**, with time as a library and naming out of the importer: before more stages are written at import
   in FIT's words.  The pgkinds are checked at its end.
3. **An activity's values, and the summary's statistics**: one new point, the TODO features that need it, and the
   components presenting themselves.
4. **Segments**: TODO's next block, after the segment frames move out of `climbs`.

No new features are added for the sake of testing the structure: power, an ASCII plot and GPX were examples that
motivated the discussion, not work wanted now (the author, 2026-12-06: TODO is long enough).

Small TODO items fill the gaps, as now.

## The pgkinds

What a package is, from `structure-kinds.md` and `kind-splitting.md`, revised by the latter's review.

**pgkind** is short for **package kind**, and **ptkind** for **point kind** (the kind of an extension point:
presentation, pipeline, variant, reach-up; step 1d).  "Kind" alone is used for too many things already (a channel's
kind, a warning's kind, a segment's kind), so each has a word of its own (the author, 2026-12-06).  The earlier notes
(`structure-kinds.md`, which called them roles, and `kind-splitting.md`) say "kind"; the commits of 2026-12-06 say
"pkind"; they mean pgkind.

*Revised in 1e (the author, 2026-12-06): "component" and "domain type" are one pgkind, **activity** (the split decided
no rule, and kept `activities` apart from the packages about activities); a package's pgkind is the directory it sits
in, `pkg/<pgkind>/<name>/`.  The current table is in dev/PACKAGES.md, "Pgkinds and ptkinds"; below, as decided before
1e.*

| pgkind | what it is | examples |
|---|---|---|
| **library** | no tables, no command, no state | `ui`, `geo`, `fold`, `args`, `zip`, `xlsx`, `time` (after 2a) |
| **resource** | owns one place outside the data: the database file, the cache, the log, the network, the server | `db`, `cache`, `log`, `download`, `bundle`, `themes`, `web` |
| **format** | knows a file's layout and turns it into the neutral record | `fit` |
| **spine** | owns what everything refers to: the user, the session and the selection, the activity and its raw data; runs the import | `user`, `selection`, `importer` |
| **reference** | tables not made from rides: loaded or made by hand, and looked up | `names` |
| **registry** | holds an open list that views and components share | `subject` |
| **component** | owns tables about activities; may write them at import; presents them to the views | `channels`, `altitude`, `tags`, `ff`, `climbs`, `segments` |
| **domain type** | a component (or a facade over several) with a plural command and a subject | `activities`, `climbs`, `ff`, `tags` |
| **view** | draws a subject from what is contributed; knows no component | `map`, `plot`, `calendar`, `summary` |

Two things changed from `kind-splitting.md`:

* **"Ingest stage" is gone.**  It said *when* a package writes (at import), not *what* it is, so packages fell between
  pgkinds and needed "facets" that were allowed in one direction only.  The principle under both is ownership: **the owner
  of a table writes it (the access model) and presents it**.  A component is that principle as a pgkind; a domain type is a
  component the user manages by name.
* **The labels follow the imports.**  `segments` makes its efforts from rides and contributes a summary section, so it is
  a component, not reference.  `selection` is the user's state, read by every command with a selection, so it is spine,
  not a stage of the import (its contribution to `importer/after` is incidental).

The rules that bite are on the low pgkinds: **a library uses only libraries; a resource uses no data; a view uses no
component, format or reference** (only libraries, resources, `subject` and `user`).  The rows above them (spine,
component, domain type) are allowed nearly everything below, and the graph among them stays a DAG, as the registry
already checks.  So the check is short, and the table of every pair of pgkinds is documentation, not a test.

`web` (a resource) imports `user/session`: decided (the author, 2026-12-06), `user` counts as context that any package
above the libraries may read.

## What the notes agree on

These are ideas that turned up independently in more than one note, or that one note raised and the others did not
dispute.

| idea | where | verdict |
|---|---|---|
| the presentation points (frames, sections) keep the types apart; keep them | all | keep, unchanged |
| make the wiring findable: each contribution's file, line and procedure; one flat list per `package.nim` | critique 2A/2B, redesign-critique 10 | **do first** (1) |
| the pgkinds written down; the low pgkinds' rules checked | kinds A, kind-splitting and its review | do: written in 1, checked after 2 |
| `fit/time` belongs in a library, not in `fit` | kinds E, critique 7, redesign 1, kind-splitting S1 | do (2a) |
| a neutral record of a ride: readings by meaning, formats as adapters | kinds "use cases", critique 1A, redesign 1, redesign-critique, kind-splitting S2 | **do** (2) |
| the importer uses no reference data: naming at import is a contribution | kind-splitting S3, its review R5 | do, without splitting `names` (2f) |
| an activity's derived values need one home; "worked out on demand" is written three ways | critique 3, redesign 2, redesign-critique 4 | do, narrowed (3) |
| each activity package presents its own data | kind-splitting S8, its review R2 and R7 | do, with the values (3) |
| a point says how many contributors it takes and in what order; delete the unused `priority` | kinds C, critique (agrees on C) | do (1) |
| the points with one contributor ("reach-up") are visible, and few: 3 of 14 | kinds, critique 5, kind-splitting | name them (1); keep `names/rides` and `user/has` |
| domain packages should name theme styles, not colours | critique 6, redesign 4 | do for plots; leave the map's scripts |
| segment frames belong to `segments`, not `climbs` | critique 8, kind-splitting S7 | do, at the start of 4 |
| thresholds generalised from heart rate | critique 4, kind-splitting S5 | only when a second threshold is wanted |

Ideas that were raised and then **rejected or deferred** by the notes themselves:

* **A rewrite into layers and lists, with thin commands at the top** (redesign 5, 6): rejected.  The hub moves rather than
  goes away, and the lists are shotgun edits (redesign-critique 7, 8).
* **Merging packages; moving every command to the top**: rejected by both critiques.
* **Splitting every package to one pgkind** (kind-splitting S4, S5): held.  Removing `names/rides` and `user/has` would cost
  five packages (`places`, `naming`, `landmarks` for `names`; `user` and `profile` for `user`) and a change to "a plural
  command goes with the package that owns its type".  Both splits move a plural command away from its table's owner, so
  they are decided together or not at all.  The moment to look again: landmarks made editable (4b), for both.
* **A declared `pgkind` in each `Package`**: not taken.  Most of a pgkind is already in the `Package`: fragments or not,
  commands or not, which points it contributes to.  A declared pgkind would say those facts a second time.  The check
  derives what it needs (1e, 2g).
* **Exports per package (kinds B3, B2)**: deferred.  They guard against a failure that has not happened, and they do
  nothing about reading the wiring.
* **Frames as SQL** (redesign 3): only where a frame is already nearly a query: the calendar's instants and shades,
  counts, sort keys and criteria.  The channel, curve, map and summary frames stay procedures.  Not a step of its own:
  done when one of those is next touched.
* **A general scheduler of derivations** (redesign 2): the right direction, but it is a build system (redesign-critique
  4).  Step 3 builds the per-activity case only, and designs on paper for the hard cases (impulses with their inputs,
  segment detection across rides) without building them.

Where the notes disagree, my view:

* **The priority of the FIT spine**: the critique says it is the most expensive problem; the kinds note calls it a
  separate question.  Both are right: no feature needs it today, but every stage written at import in FIT's words adds to
  it, and step 3 will add stages.  So it goes before 3, not after.
* **Where the plot's point lives**: in `plot`, as long as an ASCII plot is a second output of `nch plot` (the critique).

## 1. See the wiring, and the pgkinds (small: about a day or two)

The cheapest answer to "opaque callbacks".  It also tells us whether anything more radical is needed: if, after it,
the author still finds a path hard to follow, we know which one and can aim at it.

* **1a. Where each contribution is made.**  `contribute` (`core/extension.nim`) records `instantiationInfo`; `nch packages
  --points` and `nch packages NAME` print the file, line and procedure of each contribution.
* **1b. One flat list per package.**  *Dropped (the author, 2026-12-06): moving every call into `package.nim` would make
  1a point at `package.nim` instead of the code.  Instead every call to `contribute` names its point's constant, which
  ends in `Point` (five were renamed; a test checks), so a grep for the constant finds every contribution.*  Was:  Every contribution is named on one line of its `package.nim`; the `contributions()`
  procedures that join others (`activities` joins nine) go.  A grep for a point finds every contributor.
* **1c. A point says its cardinality and its order.**  *Done differently (the author, 2026-12-06): no point needs a cardinality.  `names/rides`
  joins its contributors' answers (the one ride found among them all), so it takes any number like the others; every
  point gives its contributions in dependency order, written once in `core/extension.nim`, and `importer/after` says
  it relies on it.  `priority` is deleted.*  Was:  `one` or `many` (checked when the registry is built, so
  `names/rides` no longer asserts at run time); `importer/after` says that it runs in dependency order.  `priority` is
  deleted (used by nothing).
* **1d. A point says its ptkind**.  *Decided (the author, 2026-12-06): declared on each point (`pointDecl`, required);
  `--points` is four tables, one under each ptkind, reach-ups last.  `calendar/days` is presentation, not a reach-up
  (data pushed up to a view), so there are three reach-ups.  Done.*  Was: in its summary: presentation, pipeline, variant or reach-up (`structure-kinds.md`, part 2),
  and `nch packages --points` groups by it.  The reach-ups stand out as the exceptions they are.
* **1e. The pgkinds written down**  *Done differently (the author, 2026-12-06): a package's pgkind is the directory
  it sits in (`pkg/<pgkind>/<name>/`, checked by the generator; a test checks the claim against what the package does);
  "component" and "domain type" became one pgkind, activity; `nch packages` shows the pgkind, and `--kind` keeps one.
  Written down in dev/PACKAGES.md, "Pgkinds and ptkinds".*  Was: in dev/PACKAGES.md: the table above, the rules of the low pgkinds, the principle of
  ownership (the owner writes and presents), and the kinds of point.  `nch packages` shows each package's pgkind, worked
  out from its `Package` where that is enough (no fragments and no command: library or resource; contributes to a view's
  point: activity package; defines one: view).  Where it is not enough, say so, and that decides whether a declaration is needed
  after all.  TODO's "`nch packages --points` is hard to understand" is closed by 1a to 1e, or is rewritten as what is
  still hard.

**Then the author tries it**: follow `nch plot activity` to a heart-rate series, and a summary line to the climb it came
from, using only the program's own output.  If that works, the redesign has no problem left to solve.

## 2. The neutral ride (medium: the one larger change)

FIT leaves the importer's contract; formats become adapters below it (`structure-critique.md`, 1A).  Each step leaves the
program working and the tests passing.

* **2a. Time to a library** (done 2026-12-06: `time`).  `fit/time` becomes a package of its own.  `activities`, `calendar`, `ff`,
  `climbs`, `segments`, `altitude` and `channels` stop depending on `fit` for it (37 imports in 8 packages, the
  importer's 11 among them).  After it, no view depends on a format.
* **2b. The readings named by meaning, low down** (done 2026-12-06; position is added in 2c, with its pair type).  A library package, `readings`: `Reading` (heart rate, cadence,
  temperature, power, speed, distance, altitude, position), each with its name, title and unit.  It is below `fit` and the
  importer, so the FIT reader can name what it produces (after 2c).  FIT's field names, the first a record has winning
  (`enhanced_speed` before `speed`, `enhanced_altitude` before `altitude`), are one table in `fit`,
  `array[Reading, seq[string]]`, and nowhere else (today they are in `channels/kinds.nim` and in the importer's
  `coordOf`).  `Samples` becomes `array[Reading, seq[Sample]]`.  The reader reads every reading it knows and
  `ImportStep.channels` goes (the one step that asked for any asked for all, and distance was always read), rather than
  a `set[Reading]` for each step.
* **2c. One store for every series (decided 2026-12-06; done 2026-12-06).**  A ride's per-second data is a set of series, one for each
  reading, in one table; `track` goes.  Today positions and the device's altitude are the importer's table `track` (raw
  int32s, 14 bytes a reading, 88 MB) and the rest are `channel_series` (gaps and changes in LEB128, about 2 bytes a
  reading), split by who owns the table, not by any difference in the data.
  * **A package of its own, `series`, in the spine above the importer** (decided 2026-12-06): it owns the table (its
    rows refer to `activity`, so it cannot be below the importer), writes every series through `importer/steps` as
    `channels` does now, and reads them back for everyone.  The importer keeps the positions in memory for what it does at
    import (cleaning, breaks, the route and its cells, the start) and stores none.  `channels` becomes `series`; its
    cadence correction goes to `activities`, beside the plot's frames.
  * **Every value a float64 in its reading's unit** (decided 2026-12-06): degrees, metres, bpm; a blob of little-endian
    floats.  No packings, no steps, no stored ranges.  What is a reading at all (0 bpm is no heart rate) is a rule of
    meaning, in `readings`, beside the unit.  The times stay as gaps in LEB128.  The cost is disk: about 370 MB of values
    where packed they take about 100 (estimated from the row counts; measured after).
  * **Position is one series of pairs**: one row, one array of times, latitude and longitude interleaved, read as a
    `Position`.  The two come from one fix and every use wants both, so the type keeps them together rather than two
    rows kept in step by hand.  The positions stored are the cleaned ones.
  * **Altitude is a series of its own**, not part of the position: it is usually another sensor (a barometer), and a
    record can have it without a position (before the fix, in a tunnel), which `track` throws away today.  `altitude`
    blends it with the terrain at the positions, matched by time.  `Coord.alt` goes.
  * About 15 files read `track` (`altitude`, `climbs`, `activities`, `ff`, naming) and change; `readTrack` becomes a
    reader of the position series, still split at the breaks.  The size of the database and the time of a full import
    are measured before and after.  The database is rebuilt by importing again.
  * **After 2f** (decided 2026-12-06): the importer's naming reads the positions of a ride with no route, and after 2c
    they are `series`', above the importer; once naming is a contribution of `names` (reference, above the spine) it can
    read them.
* **2d. The neutral record** (done 2026-12-06).  `ActivityData`, the timer's segments and breaks, and the neutral half of
  `importer/extract.nim` (sorting, de-duplicating, `distanceOf`, `parts`, `breaksOf`) go to a package (`ride`?) that the
  FIT reader produces and the importer consumes: a ride is its sessions' times, timer segments and breaks, and its
  series (2c).  The sport becomes a neutral name, mapped in the reader (`tags/sport.nim`
  stops reading FIT's names).
  * **Decided 2026-12-06** (to be checked against a second format when there is one):
    * **A reader hands over the raw recording** (`ride.Recording`): what the file says, unsorted and uncleaned (the
      sessions' times and sport, the positions as fixes, the samples of each reading, the timer's events).  One neutral
      `finish` makes the activities of it (sorting, the last of a second, records to sessions, cleaning, the timer's
      segments, breaks, parts, distance), so a second reader only decodes, and every rule is written once.
    * **`ride` is a library** holding the recording, `ActivityData`, `finish`, and `coord`, `clean` and `stretch` (pure
      already) from the importer; the FIT half is `fit/activity.nim`.  The importer keeps what touches the database.
    * **The sport is text in our words**: the reader translates the names it knows (a table in `fit`: `generic` is
      none) and passes through those it does not, as it found them; the word lives in the tag.  `ride/sport.nim` has an
      enum of the sports the program has rules about and `parseSport` (an unknown word is a plain `skOther`), so that
      "on foot" is a set the compiler checks.
* **2e. The plumbing** (done 2026-12-06: `importer/readers.nim`, the formats as an enum of extensions and a `Readers`
  that makes each reader when a file first needs it; a worker makes its own from `Shared`, plain data; a file named by
  hand keeps being tried as FIT whatever its extension).  `walk`, `batch`, `pool` and `decodeFile` choose a reader by extension (a `case`, not a point,
  while there are two formats or fewer).
* **2f. Naming at import is a contribution** (done 2026-12-06: the importer keeps `named.nim`, its owner's functions
  on the name's columns; the contributions are called after every import, new activities or none, and one that fails
  makes the exit status 1, decided with the author).  `importer/naming.nim` and `namingshown.nim` move to `names`, which
  contributes to `importer/after` and so depends on `importer`.  The importer stops depending on `names`.  `activities`
  and `climbs` are above both, so there is no cycle.  What `nch import` prints about naming comes from the contribution,
  as altitude's and climbs' lines do.  `activities --rename` calls `names` directly.  The spine then uses no reference
  data.
* **2g. The pgkinds checked** (done 2026-12-06: the rules in `core/kinds.pgUses`, with `user` as context; `near/distance`
  moved to `db`, and `editable`'s parse takes the command's type for the selection's flags, `Raw[T, X]`).  The imports test (`tests/core/test_imports.nim`) refuses an edge that breaks a rule of the
  low pgkinds (library, resource, view), naming the two packages, their pgkinds and the rule.  The pgkinds come from 1e.  It
  goes here because 2a and 2f remove the last edges that would fail it (a view on `fit`; the spine on `names`).

After 2, a second format (GPX, say) would be one package and a line in the `case`.  **TODO's truncated FIT file** fits naturally just
after 2d, since it is a change to the FIT reader alone.

The alternative is to leave 2b to 2e until a second format is actually wanted, and do 2a, 2f and 2g only.  That is
cheaper now, but step 3 adds stages that read readings, and each one would be written in FIT's words.  I recommend doing
all of 2.

## 3. An activity's values, the activity packages presenting themselves, and the summary's statistics (TODO §1, parts B, C and E)

The statistics (B) are the "second value" after which the critique recommends a point (critique 3A), so this is when it
is made.  It also settles what an activity's own data are, which is what "each activity package presents its own data" needs.

* **3a. A design note** (`dev/values.md`; done 2026-12-06, and it changes some of what follows: the point is in
  `subject`, not `activities`; values are worked out on demand first; `importer/after` stays for the selections).  A point `activities/values`: each value has a name, a unit, an SQL expression
  over the activity (or a stored column), and optionally how it is worked out when missing.  `activities` makes its
  sort keys, its range criteria, its optional columns and a summary line from them, so the closed lists in
  `activities/sorting.nim` and `table.nim` open.  The contributors are `importer` (distance, times), `altitude` (the
  total climb), `ff` (the impulse) and `climbs` (a count).  The note also decides:
  * **stored at import, or worked out when wanted**, per value.  TODO §1.2, "the shape of an activity stored at import",
    is one case of this and is folded in.
  * **One way to "work out what is missing"** for values of one activity, replacing `climbs/work.nim` and ff's
    `ensureFirst`/`ensureSelected` passed as `prepare`.  The impulses (whose inputs are thresholds, models and tags) and
    segment detection (across rides) are sketched on paper as the hard cases, to make sure the design does not shut
    them out.  They are not built here.
  * whether `activities/criteria` (a reach-up today) becomes a special case of values.
  * **how an activity package names the subject it contributes to** without depending on `activities` (3b).  Not by moving the
    subject's name into the spine, which would put a view's vocabulary in the importer.  Instead, a subject is named by
    a name the registry checks at start, as points are checked by name now.
* **3b. Each activity package presents its own data** (done 2026-12-06, A1 and B1 with the author: `altitude` contributes
  the altitude frame (`altitude/plotframe.nim`) and `ff` the impulse frame and shade (`ff/selectedimpulse.nim`), each for a
  subject named by a string; the frames of the readings the device recorded stay in `activities`, which has the spine's
  `series` already; a line over one activity breaks where its subject says, `Subject.gaps` (the breaks over time), done
  by the plot for every frame of lines, whoever made it; a test checks that every frame and section names a registered
  subject; `activities` no longer depends on `altitude` or `ff`).  Was: `channels` contributes its 8 plot frames, `altitude` the altitude
  frame, and `ff` the impulse frame and the impulse shade (`activities/plotframes.nim`, `calendarframe.nim`: `ff`'s data,
  drawn by `activities` today).  `activities` keeps what is the activity's own: the subject, the criteria, the list, the
  ride's summary section, the routes and the heat (from the spine's tables), and the breaks.  It stops depending on
  `channels`, `altitude` and `ff`.  The test of it: a new activity package (power, say) would add frames without editing `activities`.
* **3c. The `impulse` and `zones` sections** (`ff`), already next in TODO §1.1; then `users --edit --sections NAME...` and
  `--clear-sections`.
* **3d. The statistics (B)**, as values.
* **3e. Best times over fixed distances (C), with their ranks (E).**  These are stored per activity, so they are the first
  new user of 3a's "work out what is missing".  The ranks reuse `segments/ranks` if the shapes allow; that is to be checked.

## 4. Segments (TODO §1.3 and §1.4; summary D; dev/segments.md, step 4)

* **4a. The segment frames move to `segments`** (critique 8A): `efforts` and `gates` with their scripts, asking
  `segments/kinds` for each kind's name and style.  `climbs/attempts.nim` is looked at for what is generic.  This is
  the ownership principle again (`segments` owns the efforts), and it is small and independent: it can be done at any
  time before 4b, earlier if a gap wants filling.
* **4b. Long climbs found whole** (a kind of segment), and **segments made by hand**, with `nch segments`.  `nch landmarks`
  belongs in the same discussion: hand-made things with places, and editable (`dev/editable-objects.md`, landmarks left).
  This is also the moment to look again at splitting `names` (kind-splitting S4): `landmark` must stay below the namers
  (`names/activity.nim` names a ride after a landmark), so only the command could move up, removing `names/rides` at the
  cost of a plural command apart from its table's owner.  `nch users` (kind-splitting S5, removing `user/has`) is
  decided at the same time, as one rule for both.
* **4c. The related items** of TODO §1.4: `nch climbs` simpler and more, its last line with totals, the selection's style
  there, efforts inheriting their activity's tags (tags step 6), and the unique index on `effort`.  TODO's "the activity
  of a climb's best effort" goes here too: a sort key by time on a segment, a value of 3a in all but name.
* **Detected segments (Strava's sense)**: a design only, using 3a's sketch of work across rides.  Building it is the
  next iteration's.

## Alongside, from TODO "independent"

These do not depend on the above, and they fit between steps: the speed spike at the start; steps at exactly 120; the
plot's wheel outside a chart; pace on the plot; themes' ties; the A1 leftovers (a frame's `summary` as a `Line`); the
fourth review's section 3 (output helpers, one fact, sentinels, dead code); editable `users`; plot frames naming theme
styles rather than colours such as `#d62728` ("everything a person reads is in the theme", applied to frames).  `calendar/days` (a view's point that names the activities in its summary) is looked at
when the calendar is next touched: either each subject's frame says which days to draw plain, or it is accepted as the
calendar's knowledge that days are days of activity.  The bigger UI items (the map's box for each ride, the plot and the
map together, tidying the plot's page) are a design discussion of their own, and I would not start them in this
iteration unless the author wants to.

## At the end

A whole-system review (the seventh) in a fresh session, before a squash.  In particular: whether 1 answered the
complaint; whether the pgkinds held, which means the check of 2g passing without exceptions added along the way; and
whether 3's values and the reach-ups that remain still look right.

## Housekeeping

Done 2026-12-06: the six notes are in `dev/review-6/`.  dev/REVIEW.md has the sixth review on top (the fifth is appendix
E), and CLAUDE.md and TODO.md say so.  The editor backups whose text is in the files they back up were deleted.  Once the plan was agreed, TODO.md's §1
became its steps 1 to 4 (the "TODO §1.x" above are of TODO.md before that).

Left:

* CLAUDE.md, after 1e and 2g: the pgkinds and the check in "general structure", in a line, pointing at dev/PACKAGES.md.
* `dev/small-fixes.md~`: the author's list of small questions (`NCH_USER`, `nch help`, `--inflate`, the log file's
  place, ...), in no file of its own and not in git.  To go through with the author, or into TODO.md.

## Decided (the author, 2026-12-06)

1. **Step 1 first**, as a test of whether the wiring complaint needs more than visibility.
2. **The pgkinds**: "component" (in 1e, merged with "domain type" as **activity**) in place of "ingest stage"; `user` is context that any package above the libraries may
   read (`web`'s case).
3. **Step 2 in full**, before step 3, so that step 3's values are written against the neutral record.
4. **Values**: the design note (3a) first, agreed before code; then 3b to 3e, one at a time.
5. **`nch landmarks` and `nch users`** stay where they are (keeping `names/rides` and `user/has`), and are decided
   together at 4b.
6. **No features to test the structure** in this iteration (power, an ASCII plot, GPX).
7. **One store for every series** (2c): `track` goes; position is one series whose values are pairs (latitude and
   longitude from one fix, kept together by the type); altitude is a series of its own (another sensor, and present
   without a position); the store is a package of its own, `series`, in the spine; every value a float64 in its
   reading's unit; 2f before 2c.

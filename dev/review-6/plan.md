# The plan for the next iteration (2026-12-06)

Drawn from the sixth review's notes: `structure-review.md` (the author's questions), `structure-kinds.md` (the
classification), `structure-critique.md` (the critical review), `redesign.md` and `redesign-critique.md` (the redesign
from zero and its opposition), and `kind-splitting.md` (splitting packages along their pkinds, with its critical review at
the end).  Also drawn from TODO.md.  It is a proposal: each step is discussed and approved before it starts.

## In short

No magic bullet, and no large change is needed.  The critiques agree that the package graph is sound where it matters
most: the views know no domain type, and a new output for a view touches no contributor.  The costs are in a few places.
In some, **a word crosses a boundary in one implementation's terms**: FIT's field names in the import, heart rate in the
training model, hex colours and scripts in frames, a fixed list of an activity's values in `activities`.  In others,
**the wiring cannot be followed from where it is used**.

Splitting packages until each has one pkind was considered and mostly not taken (`kind-splitting.md`, its review).  The
pkinds are worth writing down and, where they bite, checking.  But the check needs few splits, and the reach-up points
that the splits would remove are cheaper than the packages that would remove them.  What is kept from it:

* the pkinds, with one change: a **component** in place of "ingest stage" (below);
* the check, for the rules that matter (libraries, resources, views), **derived from what packages do**;
* the splits that are small or already planned: `time` out of `fit`, the format out of the importer, the segment frames
  into `segments`, naming at import out of the importer (without splitting `names`);
* **each component presents its own data**, with the values point.

The one change of medium size is the neutral ride, which makes the import independent of FIT.  The rest is small: fixes
to the mechanism, documents, a check, and one new extension point for an activity's values.  These sit between the
features TODO already has (the summary's statistics, best times, segments), and several of those features need them.

The order:

1. **See the wiring, and the pkinds**: small, and aimed at the author's complaint.  It also decides whether anything bigger
   is needed.
2. **The neutral ride**, with time as a library and naming out of the importer: before more stages are written at import
   in FIT's words.  The pkinds are checked at its end.
3. **An activity's values, and the summary's statistics**: one new point, the TODO features that need it, and the
   components presenting themselves.
4. **Segments**: TODO's next block, after the segment frames move out of `climbs`.
5. **Features that test the structure**, if wanted: power, an ASCII plot, GPX.

Small TODO items fill the gaps, as now.

## The pkinds

What a package is, from `structure-kinds.md` and `kind-splitting.md`, revised by the latter's review.

**pkind** is short for **package kind**.  "Kind" alone is used for too many things already (a channel's kind, a warning's
kind, a segment's kind, a point's kind), so the kind of a package has a word of its own.  The earlier notes
(`structure-kinds.md`, which called them roles, and `kind-splitting.md`) say "kind"; they mean pkind.

| pkind | what it is | examples |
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
  pkinds and needed "facets" that were allowed in one direction only.  The principle under both is ownership: **the owner
  of a table writes it (the access model) and presents it**.  A component is that principle as a pkind; a domain type is a
  component the user manages by name.
* **The labels follow the imports.**  `segments` makes its efforts from rides and contributes a summary section, so it is
  a component, not reference.  `selection` is the user's state, read by every command with a selection, so it is spine,
  not a stage of the import (its contribution to `importer/after` is incidental).

The rules that bite are on the low pkinds: **a library uses only libraries; a resource uses no data; a view uses no
component, format or reference** (only libraries, resources, `subject` and `user`).  The rows above them (spine,
component, domain type) are allowed nearly everything below, and the graph among them stays a DAG, as the registry
already checks.  So the check is short, and the table of every pair of pkinds is documentation, not a test.

One open case: `web` (a resource) imports `user/session`.  Either `user` counts as context that any package above the
libraries may read (57 files import `user/session`), or `web` is handed the user by its caller.  I recommend the first:
"who the command is for" is not data in the sense the rule means.

## What the notes agree on

These are ideas that turned up independently in more than one note, or that one note raised and the others did not
dispute.

| idea | where | verdict |
|---|---|---|
| the presentation points (frames, sections) keep the types apart; keep them | all | keep, unchanged |
| make the wiring findable: each contribution's file, line and procedure; one flat list per `package.nim` | critique 2A/2B, redesign-critique 10 | **do first** (1) |
| the pkinds written down; the low pkinds' rules checked | kinds A, kind-splitting and its review | do: written in 1, checked after 2 |
| `fit/time` belongs in a library, not in `fit` | kinds E, critique 7, redesign 1, kind-splitting S1 | do (2a) |
| a neutral record of a ride: readings by meaning, formats as adapters | kinds "use cases", critique 1A, redesign 1, redesign-critique, kind-splitting S2 | **do** (2) |
| the importer uses no reference data: naming at import is a contribution | kind-splitting S3, its review R5 | do, without splitting `names` (2e) |
| an activity's derived values need one home; "worked out on demand" is written three ways | critique 3, redesign 2, redesign-critique 4 | do, narrowed (3) |
| each component presents its own data | kind-splitting S8, its review R2 and R7 | do, with the values (3) |
| a point says how many contributors it takes and in what order; delete the unused `priority` | kinds C, critique (agrees on C) | do (1) |
| the points with one contributor ("reach-up") are visible, and few: 4 of 14 | kinds, critique 5, kind-splitting | name them (1); keep `names/rides` and `user/has` |
| domain packages should name theme styles, not colours | critique 6, redesign 4 | do for plots; leave the map's scripts |
| segment frames belong to `segments`, not `climbs` | critique 8, kind-splitting S7 | do, at the start of 4 |
| thresholds generalised from heart rate | critique 4, kind-splitting S5 | only when power comes (5) |

Ideas that were raised and then **rejected or deferred** by the notes themselves:

* **A rewrite into layers and lists, with thin commands at the top** (redesign 5, 6): rejected.  The hub moves rather than
  goes away, and the lists are shotgun edits (redesign-critique 7, 8).
* **Merging packages; moving every command to the top**: rejected by both critiques.
* **Splitting every package to one pkind** (kind-splitting S4, S5): held.  Removing `names/rides` and `user/has` would cost
  five packages (`places`, `naming`, `landmarks` for `names`; `user` and `profile` for `user`) and a change to "a plural
  command goes with the package that owns its type".  Both splits move a plural command away from its table's owner, so
  they are decided together or not at all.  The moment to look again: power's thresholds (5a) for `user`, and landmarks
  made editable (4b) for `names`.
* **A declared `pkind` in each `Package`**: not taken.  Most of a pkind is already in the `Package`: fragments or not,
  commands or not, which points it contributes to.  A declared pkind would say those facts a second time.  The check
  derives what it needs (1e, 2f).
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

## 1. See the wiring, and the pkinds (small: about a day or two)

The cheapest answer to "opaque callbacks".  It also tells us whether anything more radical is needed: if, after it,
the author still finds a path hard to follow, we know which one and can aim at it.

* **1a. Where each contribution is made.**  `contribute` (`core/extension.nim`) records `instantiationInfo`; `nch packages
  --points` and `nch packages NAME` print the file, line and procedure of each contribution.
* **1b. One flat list per package.**  Every contribution is named on one line of its `package.nim`; the `contributions()`
  procedures that join others (`activities` joins nine) go.  A grep for a point finds every contributor.
* **1c. A point says its cardinality and its order.**  `one` or `many` (checked when the registry is built, so
  `names/rides` no longer asserts at run time); `importer/after` says that it runs in dependency order.  `priority` is
  deleted (used by nothing).
* **1d. A point says its kind** in its summary: presentation, pipeline, variant or reach-up (`structure-kinds.md`, part 2),
  and `nch packages --points` groups by it.  The reach-ups stand out as the exceptions they are.
* **1e. The pkinds written down** in dev/PACKAGES.md: the table above, the rules of the low pkinds, the principle of
  ownership (the owner writes and presents), and the kinds of point.  `nch packages` shows each package's pkind, worked
  out from its `Package` where that is enough (no fragments and no command: library or resource; contributes to a view's
  point: component; defines one: view).  Where it is not enough, say so, and that decides whether a declaration is needed
  after all.  TODO's "`nch packages --points` is hard to understand" is closed by 1a to 1e, or is rewritten as what is
  still hard.

**Then the author tries it**: follow `nch plot activity` to a heart-rate series, and a summary line to the climb it came
from, using only the program's own output.  If that works, the redesign has no problem left to solve.

## 2. The neutral ride (medium: the one larger change)

FIT leaves the importer's contract; formats become adapters below it (`structure-critique.md`, 1A).  Each step leaves the
program working and the tests passing.

* **2a. Time to a library.**  `fit/time` becomes a package of its own (`time`?).  `activities`, `calendar`, `ff`,
  `climbs`, `segments`, `altitude` and `channels` stop depending on `fit` for it (37 imports in 8 packages, the
  importer's 11 among them).  After it, no view depends on a format.
* **2b. The readings named by meaning, low down.**  The vocabulary of `ChannelKind` (its name, unit and title) moves
  below the importer.  Packing and storage stay in `channels`; FIT's field names (`enhanced_speed` before `speed`) move
  to the FIT side.  `ImportStep.channels` becomes a `set[ChannelKind]`; `Samples` is keyed by kind.
* **2c. The neutral record.**  `ActivityData`, the timer's segments and breaks, and the neutral half of
  `importer/extract.nim` (sorting, de-duplicating, `distanceOf`, `parts`, `breaksOf`) go to a package (`ride`?) that the
  FIT reader produces and the importer consumes.  The sport becomes a neutral name, mapped in the reader (`tags/sport.nim`
  stops reading FIT's names).
* **2d. The plumbing.**  `walk`, `batch`, `pool` and `decodeFile` choose a reader by extension (a `case`, not a point,
  while there are two formats or fewer).
* **2e. Naming at import is a contribution.**  `importer/naming.nim` and `namingshown.nim` move to `names`, which
  contributes to `importer/after` and so depends on `importer`.  The importer stops depending on `names`.  `activities`
  and `climbs` are above both, so there is no cycle.  What `nch import` prints about naming comes from the contribution,
  as altitude's and climbs' lines do.  `activities --rename` calls `names` directly.  The spine then uses no reference
  data.
* **2f. The pkinds checked.**  The imports test (`tests/core/test_imports.nim`) refuses an edge that breaks a rule of the
  low pkinds (library, resource, view), naming the two packages, their pkinds and the rule.  The pkinds come from 1e.  It
  goes here because 2a and 2e remove the last edges that would fail it (a view on `fit`; the spine on `names`).

After 2, a GPX reader is one package and a line in the `case` (5c).  **TODO's truncated FIT file** fits naturally just
after 2c, since it is a change to the FIT reader alone.

The alternative is to leave 2b to 2d until a second format is actually wanted, and do 2a, 2e and 2f only.  That is
cheaper now, but step 3 adds stages that read readings, and each one would be written in FIT's words.  I recommend doing
all of 2.

## 3. An activity's values, the components presenting themselves, and the summary's statistics (TODO §1, parts B, C and E)

The statistics (B) are the "second value" after which the critique recommends a point (critique 3A), so this is when it
is made.  It also settles what an activity's own data are, which is what "each component presents its own data" needs.

* **3a. A design note** (`dev/values.md`).  A point `activities/values`: each value has a name, a unit, an SQL expression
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
  * **how a component names the subject it contributes to** without depending on `activities` (3b).  Not by moving the
    subject's name into the spine, which would put a view's vocabulary in the importer.  Instead, a subject is named by
    a name the registry checks at start, as points are checked by name now.
* **3b. Each component presents its own data.**  `channels` contributes its 8 plot frames, `altitude` the altitude
  frame, and `ff` the impulse frame and the impulse shade (`activities/plotframes.nim`, `calendarframe.nim`: `ff`'s data,
  drawn by `activities` today).  `activities` keeps what is the activity's own: the subject, the criteria, the list, the
  ride's summary section, the routes and the heat (from the spine's tables), and the breaks.  It stops depending on
  `channels`, `altitude` and `ff`.  The test of it: power (5a) adds frames without editing `activities`.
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
  cost of a plural command apart from its table's owner.  Decided with S5 (5a), as one rule.
* **4c. The related items** of TODO §1.4: `nch climbs` simpler and more, its last line with totals, the selection's style
  there, efforts inheriting their activity's tags (tags step 6), and the unique index on `effort`.  TODO's "the activity
  of a climb's best effort" goes here too: a sort key by time on a segment, a value of 3a in all but name.
* **Detected segments (Strava's sense)**: a design only, using 3a's sketch of work across rides.  Building it is the
  next iteration's.

## 5. Features that test the structure (optional; the author chooses)

Each is wanted for itself, and each is also a check that 1 to 4 worked.

* **5a. Power** (`structure-critique.md`, change 1).  A `power` package, a component: NP, mean and work as values of 3a;
  its plot frames; a summary section; `calendar/shades`.  FTP and power zones join the heart-rate thresholds, generalising
  `Heart` to a threshold of a measure.  `ff` gains a source (heart rate or power), which un-shapes it from heart rate in
  its six places.  The test: `activities` is not edited.  This is the moment to decide whether the thresholds and `nch
  users` leave `user` for a package above the importer (kind-splitting S5, removing `user/has`), together with 4b's
  question about `nch landmarks`.
* **5b. An ASCII plot**: `nch plot --text`.  Before it, plot frames name theme styles rather than `#d62728`, and the
  page's ticking (`alone`, `several`) leaves the frames.  This is the "everything a person reads is in the theme" rule
  applied to frames, worth doing on its own.  The test: no contributor is touched.  A second view also tests 2f's rule
  for views.
* **5c. GPX**, if the author has GPX files to read.  The test: one package and one line.  It also has to decide what a ride
  with no timer events means for breaks (one stretch).

## Alongside, from TODO "independent"

These do not depend on the above, and they fit between steps: the speed spike at the start; steps at exactly 120; the
plot's wheel outside a chart; pace on the plot; themes' ties; the A1 leftovers (a frame's `summary` as a `Line`); the
fourth review's section 3 (output helpers, one fact, sentinels, dead code); editable `users` (it goes with 5a's
thresholds, if power comes).  `calendar/days` (a view's point that names the activities in its summary) is looked at
when the calendar is next touched: either each subject's frame says which days to draw plain, or it is accepted as the
calendar's knowledge that days are days of activity.  The bigger UI items (the map's box for each ride, the plot and the
map together, tidying the plot's page) are a design discussion of their own, and I would not start them in this
iteration unless the author wants to.

## At the end

A whole-system review (the seventh) in a fresh session, before a squash.  In particular: whether 1 answered the
complaint; whether the pkinds held, which means the check of 2f passing without exceptions added along the way; and
whether 3's values and the reach-ups that remain still look right.

## Housekeeping

Done 2026-12-06: the six notes are in `dev/review-6/`.  dev/REVIEW.md has the sixth review on top (the fifth is appendix
E), and CLAUDE.md and TODO.md say so.  The editor backups whose text is in the files they back up were deleted.

Left:

* TODO.md, once this plan is agreed: §1 is reordered into steps 3 and 4 above; new entries for 1 and 2; "`nch packages
  --points` is hard to understand" points at step 1.
* CLAUDE.md, after 1e and 2f: the pkinds and the check in "general structure", in a line, pointing at dev/PACKAGES.md.
* `dev/small-fixes.md~`: the author's list of small questions (`NCH_USER`, `nch help`, `--inflate`, the log file's
  place, ...), in no file of its own and not in git.  To go through with the author, or into TODO.md.

## Questions for the author

1. Is **1 first** right, as a test of whether the wiring complaint needs more than visibility?
2. **The pkinds**: is "component" in place of "ingest stage" right, and should `user` count as context any package may
   read (`web`'s case)?
3. **2 in full, or only 2a, 2e and 2f now**?  My recommendation is in full, before 3.
4. **Values (3a)**: is a design note first, then 3b to 3e, the right grain?
5. **`nch landmarks` and `nch users`**: leave both where they are for now (keeping `names/rides` and `user/has`) and
   decide them together at 4b and 5a?
6. Which of **power, ASCII plot, GPX** (if any) are wanted in this iteration?

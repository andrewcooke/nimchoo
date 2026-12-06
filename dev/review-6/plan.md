# The plan for the next iteration (2026-12-06)

**On hold** (the author, 2026-12-06): splitting packages along their kinds is to be settled first
(`kind-splitting.md`, then a critical review of it).  The plan is revised afterwards: some of its steps (2a, 2b to 2d,
4a, question 4) are splits of that kind, and the roles of step 1 depend on the outcome.

Drawn from the sixth review's notes (`structure-review.md`, the author's questions; `structure-kinds.md`, the
classification; `structure-critique.md`, the critical review; `redesign.md` and `redesign-critique.md`, the redesign from
zero and its opposition) and from TODO.md.  A proposal: each step is discussed and approved before it starts.

## In short

No magic bullet, and no large change is needed.  The redesign's critique and the structure critique agree that
the package graph is sound where it matters most: the views know no domain type, and a new output for a view touches
no contributor.  The costs are in a few places where **a word crosses a boundary in one implementation's terms**: FIT's
field names in the import, heart rate in the training model, hex colours and scripts in frames, a fixed list of an
activity's values in `activities`.  Then there is **wiring that cannot be followed from where it is used**.

The one change of medium size is the neutral ride (making the import independent of FIT).  The rest is small: fixes
to the mechanism, a document or two, and one new extension point for an activity's values.  These sit between the
features TODO already has (the summary's statistics, best times, segments), and several of those features need them.

The order:

1. **See the wiring**: small, and aimed at the author's complaint.  It also decides whether anything bigger is needed.
2. **The neutral ride**: before more stages are written at import in FIT's words.
3. **An activity's values, and the summary's statistics**: one new point, and the TODO features that need it.
4. **Segments**: TODO's next block, after the segment frames move out of `climbs`.
5. **Features that test the structure**, if wanted: power, an ASCII plot, GPX.

Small TODO items fill the gaps, as now.

## What the notes agree on

These are ideas that turned up independently in more than one note, or that one note raised and the others did not
dispute.

| idea | where | verdict |
|---|---|---|
| the presentation points (frames, sections) keep the types apart; keep them | all five | keep, unchanged |
| make the wiring findable: each contribution's file, line and procedure; one flat list per `package.nim` | critique 2A/2B, redesign-critique 10 | **do first** |
| `fit/time` belongs in a library, not in `fit` | kinds E, critique 7, redesign 1 | do (part of 2) |
| a neutral record of a ride: readings by meaning, formats as adapters | kinds "use cases", critique 1A, redesign 1, redesign-critique | **do** (2) |
| an activity's derived values need one home; "worked out on demand" is written three ways | critique 3, redesign 2, redesign-critique 4 | do, narrowed (3) |
| a point says how many contributors it takes and in what order; delete the unused `priority` | kinds C, critique (agrees on C) | do (1) |
| the points with one contributor ("reach-up") are visible, and few: 3 or 4 of 14 | kinds, critique 5 | name them; remove one (1, 2) |
| domain packages should name theme styles, not colours | critique 6, redesign 4 | do for plots; leave the map's scripts |
| segment frames belong to `segments`, not `climbs` | critique 8 | do, at the start of 4 |
| thresholds generalised from heart rate | critique 4 | only when power comes (5) |

Ideas that were raised and then **rejected or deferred** by the notes themselves:

* **A rewrite into layers and lists, with thin commands at the top** (redesign 5, 6): rejected.  The hub moves rather than
  goes away, and the lists are shotgun edits (redesign-critique 7, 8).
* **Frames as SQL** (redesign 3): only where a frame is already nearly a query: the calendar's instants and shades,
  counts, sort keys and criteria.  The channel, curve, map and summary frames stay procedures.  Not a step of its own:
  done when one of those is next touched.
* **Merging packages; moving every command to the top**: rejected by both critiques.
* **Roles declared and checked (kinds A); exports per package (kinds B3, B2)**: deferred.  They guard against a failure
  that has not happened, and they do nothing about reading the wiring.  But the author named the separation of types as
  the thing most worth keeping, so step 1 writes the roles down (documentation, not enforcement), and a guard test can
  come cheaply if a new view is ever added (the ASCII plot, 5).
* **A general scheduler of derivations** (redesign 2): the right direction, but it is a build system (redesign-critique
  4).  Step 3 builds the per-activity case only, and designs on paper for the hard cases (impulses with their inputs,
  segment detection across rides) without building them.

Where the notes disagree, my view:

* **The priority of the FIT spine**: the critique says it is the most expensive problem; the kinds note calls it a
  separate question.  Both are right: no feature needs it today, but every stage written at import in FIT's words adds to
  it, and step 3 will add stages.  So it goes before 3, not after.
* **3 or 4 reach-ups**: 4 (`calendar/days` names its one contributor in its own summary).  It does not change the plan.
* **Where the plot's point lives**: in `plot`, as long as an ASCII plot is a second output of `nch plot` (the critique).

## 1. See the wiring (small: about a day or two)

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
* **1e. The roles and the kinds written down** in dev/PACKAGES.md: the roles of a package (library, resource, format,
  spine, ingest stage, reference, domain type, view, registry), which may use which, and the kinds of point.  These are
  documentation, not checks (see "deferred" above).  TODO's idea "`nch packages --points` is hard to understand" is
  closed by 1a to 1e, or is rewritten as what is still hard.

**Then the author tries it**: follow `nch plot activity` to a heart-rate series, and a summary line to the climb it came
from, using only the program's own output.  If that works, the redesign has no problem left to solve.

## 2. The neutral ride (medium: the one larger change)

FIT leaves the importer's contract; formats become adapters below it (`structure-critique.md`, 1A).  Each step leaves the
program working and the tests passing.

* **2a. Time to a library.**  `fit/time` becomes a package of its own (`time`?).  `activities`, `calendar`,
  `ff`, `climbs`, `segments`, `altitude` and `channels` stop depending on `fit` for it (37 files in 8 packages, the
  importer's 11 among them).
* **2b. The readings named by meaning, low down.**  The vocabulary of `ChannelKind` (its name, unit and title) moves
  below the importer.  Packing and storage stay in `channels`; FIT's field names (`enhanced_speed` before `speed`) move
  to the FIT side.  `ImportStep.channels` becomes a `set[ChannelKind]`; `Samples` is keyed by kind.
* **2c. The neutral record.**  `ActivityData`, the timer's segments and breaks, and the neutral half of
  `importer/extract.nim` (sorting, de-duplicating, `distanceOf`, `parts`, `breaksOf`) go to a package (`ride`?) that the
  FIT reader produces and the importer consumes.  The sport becomes a neutral name, mapped in the reader (`tags/sport.nim`
  stops reading FIT's names).
* **2d. The plumbing.**  `walk`, `batch`, `pool` and `decodeFile` choose a reader by extension (a `case`, not a point,
  while there are two formats or fewer).

After 2, a GPX reader is one package and a line in the `case` (5c).  **TODO's truncated FIT file** fits naturally just
after 2c, since it is a change to the FIT reader alone.

The alternative is to leave 2b to 2d until a second format is actually wanted, and do only 2a.  That is cheaper now,
but step 3 adds stages that read readings, and each one would be written in FIT's words.  I recommend doing all of 2.

## 3. An activity's values, and the summary's statistics (TODO §1, parts B, C and E)

The statistics (B) are the "second value" after which the critique recommends a point (critique 3A), so this is when it
is made.

* **3a. A design note** (`dev/values.md`).  A point `activities/values`: each value has a name, a unit, an SQL expression
  over the activity (or a stored column), and optionally how it is worked out when missing.  `activities` makes its
  sort keys, its range criteria, its optional columns and a summary line from them, so the closed lists in
  `activities/sorting.nim` and `table.nim` open.  The contributors are `importer` (distance, times), `altitude` (the
  total climb), `ff` (the impulse) and `climbs` (a count).  The impulse frames could then go back to `ff`.  The note also
  decides:
  * **stored at import, or worked out when wanted**, per value.  TODO §1.2, "the shape of an activity stored at import",
    is one case of this and is folded in.
  * **One way to "work out what is missing"** for values of one activity, replacing `climbs/work.nim` and ff's
    `ensureFirst`/`ensureSelected` passed as `prepare`.  The impulses (whose inputs are thresholds, models and tags) and
    segment detection (across rides) are sketched on paper as the hard cases, to make sure the design does not shut
    them out.  They are not built here.
  * whether `activities/criteria` (a reach-up today) becomes a special case of values.
* **3b. The `impulse` and `zones` sections** (`ff`), already next in TODO §1.1; then `users --edit --sections NAME...` and
  `--clear-sections`.
* **3c. The statistics (B)**, as values.
* **3d. Best times over fixed distances (C), with their ranks (E).**  These are stored per activity, so they are the first
  new user of 3a's "work out what is missing".  The ranks reuse `segments/ranks` if the shapes allow; that is to be checked.

## 4. Segments (TODO §1.3 and §1.4; summary D; dev/segments.md, step 4)

* **4a. The segment frames move to `segments`** (critique 8A): `efforts` and `gates` with their scripts, asking
  `segments/kinds` for each kind's name and style.  `climbs/attempts.nim` is looked at for what is generic.
* **4b. Long climbs found whole** (a kind of segment), and **segments made by hand**, with `nch segments`.  `nch landmarks`
  belongs in the same discussion: hand-made things with places, and editable (`dev/editable-objects.md`, landmarks left).
* **4c. The related items** of TODO §1.4: `nch climbs` simpler and more, its last line with totals, the selection's style
  there, efforts inheriting their activity's tags (tags step 6), and the unique index on `effort`.  TODO's "the activity
  of a climb's best effort" goes here too: a sort key by time on a segment, a value of 3a in all but name.
* **Detected segments (Strava's sense)**: a design only, using 3a's sketch of work across rides.  Building it is the
  next iteration's.

**`names/rides`** (a reach-up with exactly one contributor) can go here, when landmarks are reworked.  Either move `nch
landmarks` to a package above `activities` (critique 2D, which bends "a plural command goes with its type"), or keep it
and leave it marked as a reach-up by 1d.  This is the author's choice; I lean to moving it, because landmarks are
becoming a hand-made thing of their own anyway.

## 5. Features that test the structure (optional; the author chooses)

Each is wanted for itself, and each is also a check that 1 to 4 worked.

* **5a. Power** (`structure-critique.md`, change 1).  A `power` package (NP, mean, work: values of 3a; a summary section;
  `calendar/shades`).  FTP and power zones go in `user`, generalising `Heart` to a threshold of a measure.  `ff` gains a
  source (heart rate or power), which un-shapes it from heart rate in its six places.  The test: `activities` is not
  edited.
* **5b. An ASCII plot**: `nch plot --text`.  Before it, plot frames name theme styles rather than `#d62728`, and the
  page's ticking (`alone`, `several`) leaves the frames.  This is the "everything a person reads is in the theme" rule
  applied to frames, worth doing on its own, and it fixes the separation in the direction that is not yet enforced.  The
  test: no contributor is touched.  If it is built, add the cheap guard test that a view depends on no domain type.
* **5c. GPX**, if the author has GPX files to read.  The test: one package and one line.  It also has to decide what a ride
  with no timer events means for breaks (one stretch).

## Alongside, from TODO "independent"

These do not depend on the above, and they fit between steps: the speed spike at the start; steps at exactly 120; the
plot's wheel outside a chart; pace on the plot; themes' ties; the A1 leftovers (a frame's `summary` as a `Line`); the
fourth review's section 3 (output helpers, one fact, sentinels, dead code); editable `users` (it goes with 5a's
thresholds, if power comes).  The bigger UI items (the map's box for each ride, the plot and the map together, tidying the
plot's page) are a design discussion of their own, and I would not start them in this iteration unless the author
wants to.

## At the end

A whole-system review (the seventh) in a fresh session, before a squash: especially whether 1 answered the complaint,
and whether 3's values and the reach-ups that remain still look right.

## Housekeeping

Done 2026-12-06: the five notes moved to `dev/review-6/`; dev/REVIEW.md has the sixth review on top (the fifth is
appendix E), and CLAUDE.md and TODO.md say so; the editor backups whose text is in the files they back up were deleted.

Left:

* TODO.md, once this plan is agreed: §1 is reordered into steps 3 and 4 above; new entries for 1 and 2; "`nch packages
  --points` is hard to understand" points at step 1.
* `dev/small-fixes.md~`: the author's list of small questions (`NCH_USER`, `nch help`, `--inflate`, the log file's
  place, ...), in no file of its own and not in git.  To go through with the author, or into TODO.md.

## Questions for the author

1. Is **1 first** right, as a test of whether the wiring complaint needs more than visibility?
2. **2 in full, or only 2a now**?  My recommendation is in full, before 3.
3. **Values (3a)**: is a design note first, then 3b to 3d, the right grain?
4. **`nch landmarks`**: move it up (removing `names/rides`), or keep it as a marked reach-up?
5. Which of **power, ASCII plot, GPX** (if any) are wanted in this iteration?

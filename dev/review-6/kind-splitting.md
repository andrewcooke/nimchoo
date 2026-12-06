# Splitting packages along their kinds (a proposal, 2026-12-06)

A proposal, for a critical review before anything was decided.  The review is at the end; what was taken from both is in
the revised plan (`plan.md`, 2026-12-06).
Facts are from the code on 2026-12-06: `nch packages`, `nch packages --points`, `nch db`, each `package.nim`, and what each
package imports from the others.

## Why

`structure-kinds.md` classified the packages into kinds (there called roles) and found that **a package often plays
several of them, and the packages with the most uses and contributions are those with the most roles**.  It did not say
what to do about it.  The critiques looked at single moves, and rejected merging wholesale, but did not examine splitting
as a method.

The proposal is to split a package where its kinds have different users or change for different reasons.  Then each
package has one kind, which gives three things:

1. **The kinds can be declared honestly and checked.**  "A view knows no domain type" (the author's first wish) becomes a
   rule in a table, which a test enforces, instead of a consequence of where cycles fall.  With mixed packages, declaring
   one kind per package means choosing "the highest", and the check is weaker than it looks.
2. **Two of the four reach-up points go** (`names/rides` and `user/has`).  Both exist because a command sits low in a
   package that has another, lower kind.
3. **The leaks found by the critique** (FIT's words in the import, a view's half-knowledge of activities, segment frames
   in `climbs`) are, in most cases, two kinds sharing one package.

## 1. The kinds

| kind | what it is | examples today |
|---|---|---|
| **library** | no tables, no command, no state | `ui`, `geo`, `fold`, `args`, `zip`, `xlsx` |
| **resource** | owns one place outside the data: the database file, the cache, the log, the network, the server | `db`, `cache`, `log`, `download`, `bundle`, `themes`, `web` |
| **format** | knows a file's layout and turns it into the neutral record | `fit` (in part) |
| **spine** | owns the entities everything refers to (the user, the activity and its raw data) and runs the import | `importer`, `user` (in part) |
| **ingest stage** | writes its tables during import, from the spine's data | `channels`, `altitude`, `selection` |
| **reference** | tables not made from rides: loaded or made by hand, and looked up | `names` (in part) |
| **registry** | holds an open list that views and domain types share | `subject` |
| **view** | draws a subject from what is contributed; knows no domain type | `map`, `plot`, `calendar`, `summary` |
| **domain type** | a thing the user manages: a plural command, a subject, contributions to the views | `climbs`, `ff`, `tags`, `segments`, `activities` |

**One refinement: a domain type may have its own ingest stage**, when the stage writes the domain type's own tables (climb
detection writes `climb`; tags at import write `activity_tag`).  Splitting those would separate a table's writer from its
owner, which the access model forbids.  So "ingest stage" is a kind of package only where the package does nothing else
(`channels`, `altitude`, `selection`); inside a domain type it is a facet, not a second kind.

### The edges allowed between kinds (a draft)

A package may depend on (✓):

| package's kind ↓ / may use → | library | resource | format | spine | ingest stage | reference | registry | view | domain type |
|---|---|---|---|---|---|---|---|---|---|
| library | ✓ | | | | | | | | |
| resource | ✓ | ✓ | | | | | | | |
| format | ✓ | ✓ | | | | | | | |
| spine | ✓ | ✓ | ✓ | ✓ | | | | | |
| ingest stage | ✓ | ✓ | | ✓ | ✓ | ✓ | | | |
| reference | ✓ | ✓ | | ✓ | | ✓ | | | |
| registry | ✓ | ✓ | | ✓ | | | | | |
| view | ✓ | ✓ | | ✓ (the user only) | | | ✓ | ✓ (`web`'s pages) | |
| domain type | ✓ | ✓ | | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |

Notes on the draft:

* **A view may use the spine for the user only** (`user/session`, which about 60 files import).  After split S5 the
  spine's `user` package holds nothing but the user and the session, so "the user only" is the whole package and needs no
  exception in the check.
* **A domain type may use another** (`activities` uses `tags`, `ff`, `climbs` uses `activities`' criteria point).  The
  graph between domain types stays a DAG, as now.
* **The spine uses a format** only until the neutral ride (plan step 2); after it, the importer chooses a reader, which
  is still this edge.
* **The spine uses no reference data**: naming at import is moved out (S3).
* `web` is a resource that views contribute to (`web/pages`); a view using a resource is in the table already.

## 2. The packages and their kinds today

The 33 packages not listed have one kind: the libraries, the resources, `channels`, `altitude`, `selection`, `subject`,
`ff`, `map`, `plot`, `summary`.  The others (`tags` and `segments` are listed for S6 and S7, though each has one kind):

| package | kinds | evidence |
|---|---|---|
| `fit` | format; library | 37 imports of `fit/time` from 8 packages, which use nothing else of `fit` |
| `importer` | spine; format; host of the pipeline; naming at import | the activity's tables, `track`, `coord`, `stretch`; `extract.nim` reads FIT records, `walk.nim` finds `.fit`, `pool.nim` loads the profile; `importer/steps`, `importer/after`; `naming.nim` and `namingshown.nim` call `names` (`importer` depends on `names`) |
| `user` | spine; domain type | `user` and `session` (used by about 60 files, views among them); `profile`, `zones` (the heart-rate threshold and zones, used by `ff`), `nch users`, the reach-up `user/has` |
| `names` | reference; library; domain type | GeoNames (`country`, `feature`, `coverage`, cells; `places`, `lookup`, `open`, `countries`, `codes`); the namers (`activity`, `climb`, `climbpick`, `shape`, `suggest`, used by `importer`, `climbs`, `activities`); landmarks (`landmark`, `nch landmarks`, the reach-up `names/rides`) |
| `tags` | domain type with an ingest stage | `activity_tag`, `nch tags`, matching (used by `activities`, `ff`); `step.nim`, `sport.nim` at import.  One table: a facet, not a split |
| `climbs` | domain type with an ingest stage; presenter of segments | detection writes `climb` (a facet); `mapframes.nim` draws efforts and gates of any segment, from `segments`' tables |
| `segments` | reference (segments and efforts) with its presenter | one kind; it gains the segment frames (S7) |
| `activities` | domain type (the activity); presenter of others' components | `nch activities`, the subject, the criteria; 10 plot frames of which 8 are channels (`channels`' table), 1 altitude (`altitude`'s), 1 breaks, the impulse frames and shade (`ff`'s), the routes and heat (`importer`'s tables) |
| `calendar` | view, with half a domain type | `calendar/days` is described as "(the activities)" and has one contributor |

## 3. The splits proposed

Each says what moves, what it removes, and its alternatives.  S1, S2 and S7 are steps of the plan already, renamed here as
splits; S3 to S6 and S8 are new.

### S1. `time` out of `fit` (library out of a format)

`fit/time.nim` becomes a package `time`.  Seven packages stop depending on `fit`, and a view (`calendar`) depends on a
library instead of a format.  Small.  No alternative worth weighing.  (Plan 2a.)

### S2. The format out of the spine (`importer`)

The neutral ride (plan 2b to 2d): the reading vocabulary and the neutral record go below the importer; FIT's knowledge
(`extract.nim`'s FIT half, the profile in `pool.nim`, `.fit` in `walk.nim`) goes to the FIT side, as a reader that
produces the record.  The importer is then spine and pipeline host, which belong together (the pipeline writes the
spine's entity).  Medium.

### S3. Naming at import becomes an ingest stage (the spine stops using reference data)

`importer/naming.nim` and `namingshown.nim` call the namers at the end of `nch import`.  They move to the `naming`
package of S4, which contributes to `importer/after`.  The importer loses its dependency on `names`.  What `nch import`
prints about naming comes from the stage, as altitude's and climbs' lines do.  `activities --rename` calls `naming`
directly, as it now calls `importer/naming`.

* Alternative: keep naming in the importer, and allow spine → reference in the table.  Simpler, but it is the one edge
  that makes the spine depend on loaded data.

### S4. `names` into three: `places`, `naming`, `landmarks`

* **`places`** (reference): GeoNames (`country`, `feature`, `coverage`, `country_cell`, `country_cell_done`) and **the
  `landmark` table**, with the search of a place by name (`places.nim`, `lookup`, `open`, `countries`, `codes`).  The
  landmark table stays here because `--from` and `--near` search your landmarks first, and those are used low down
  (`near`, the criteria of `activities` and `climbs`).
* **`naming`** (a library, with the ingest stage of S3): the namers (`activity`, `climb`, `climbpick`, `shape`,
  `suggest`), using `places`.
* **`landmarks`** (domain type, a command only): `nch landmarks`, above `activities`.  It imports `activities` and
  `naming` directly, so **`names/rides` goes**.  It writes `landmark` through `places`' functions (only the owner writes
  its table).

The cost: **a plural command no longer sits with the package that owns its table.**  CLAUDE.md's "a plural command goes
with the package that owns its type" would read "with its type's domain package", where a domain package may own no table
(as `activities` owns none today).

* Alternative A: only `naming` out (two packages), `nch landmarks` stays in `places` with its reach-up.
* Alternative B: as proposed, but `landmark` moves to `landmarks` too, and the search of places by name gets the
  landmarks through a point (a new reach-up, the one S4 removes, turned round).  Worse.

### S5. `user` into the spine and a profile

* **`user`** (spine): the `user` table, `session` (which user a command works for), making the default user.  Nothing
  else.  Every package that needs only "who" keeps depending on it, the views included.
* **`profile`** (domain type): `user_profile`, the thresholds and zones (`profile.nim`, `zones.nim`), and `nch users`.
  It sits above `importer`, so it counts a user's activities directly: **`user/has` goes**.  `ff` depends on `profile`
  for the thresholds.  Power's FTP and zones (plan 5a) go here.

This disagrees with `structure-critique.md`, problem 4, which kept the thresholds in `user` and called a separate package
"splitting `nch users` for no gain".  Here `nch users` is not split: it moves whole, to the package above.  The gains are
a reach-up removed, and a spine that views may use without seeing heart-rate zones.

* Alternative: `nch users` stays in `user`, only the thresholds move out.  Then `user/has` stays and `nch users` cannot
  edit the thresholds without a point of its own.  Worse.
* Name: `profile`, `rider` or `athlete`; and the command could become `nch profile`.  For the author.

### S6. `tags`: no split

The ingest stage writes `activity_tag`, the table of the domain type: a facet (section 1).  After S2 its import step reads
a neutral sport, not FIT's names.

### S7. The segment frames out of `climbs` into `segments`

`efforts` and `gates`, with their scripts, move to `segments` and ask `segments/kinds` for each kind's name and style
(plan 4a, critique 8A).  `climbs` keeps the frames of climbs.

### S8. Each component presents itself (optional; the largest question)

`activities` presents data it does not own: the channel frames (`channels`' table), the altitude frame (`altitude`'s),
the impulse frames and shade (`ff`'s).  Under the reading of the activity as an id with components, each component's
owner would contribute its own frames to the activity's subject:

* `channels` contributes the 8 channel frames, `altitude` the altitude frame, `ff` the impulse frames and shade.
* `activities` keeps what is the activity's own: the subject, the criteria, the list, the ride summary section, the
  routes and heat on the map (from the spine's tables), the breaks.
* `activities` stops depending on `ff`, `channels` and `altitude`, and is a smaller facade.

What it needs: the activity's subject must be known below `activities` (a frame names its subject), so the subject's
name and description go to the spine (the activity is the spine's entity).  `channels` and `altitude` then depend on
`plot` (an ingest stage using a view: not in the draft table; they would be domain types, or the table gains the edge).

* Alternative: keep presentation in the facade, as now.  The cost is the one the critique measured: `activities` depends
  on 23 packages, and a new component (power) edits it.
* My view: worth it, but only with the values point (plan step 3), which settles what an activity's own data are.  It
  should be decided in the review, not now.

### S9. `calendar/days` (no split; noted)

A view's point that names the activities in its summary, with one contributor.  It is a view half-knowing a domain type;
the fix is either a subject's frame that gives "the days to draw plain" (each subject decides), or to accept it as the
calendar's knowledge that days are days of activity.  To look at in the review, not a split.

## 4. The result

| | now | after S1 to S7 |
|---|---|---|
| packages | 42 | 46 (`time`, `places`, `naming`, `landmarks`, `profile`; `names` gone) |
| packages with more than one kind | 7 (`fit`, `importer`, `user`, `names`, `climbs`, `activities`, `calendar`) | 2 (`activities` until S8, `calendar` with its point) |
| reach-up points | 4 | 2 (`activities/criteria`, `calendar/days`) |
| kinds checked | no | yes, by the imports test, from a `kind` in each `Package` and the table of section 1 |

The check itself (plan option A): a `kind` field in `Package`, required; the table of allowed edges in `core`; the imports
test refuses an edge the table does not allow, saying the two packages, their kinds and the rule.

## 5. Order and size

1. S1 (small) and S7 (small) are independent of the rest.
2. S4 with S3 (medium): the largest of the new ones, and the one that tests the rule about plural commands.
3. S5 (small to medium).
4. The kinds declared and checked: once 1 to 3 are done, so that each declaration is true.
5. S2 (medium), the neutral ride, as in the plan.
6. S8, if the review agrees, with the plan's values point.

## Questions for the critical review

1. Are the kinds right, and is "a domain type's own ingest stage is a facet" a principle or an excuse?
2. Is the table of edges right?  In particular: the view → spine edge, domain type → domain type, and whether a split
   that needs a new edge (S8's `channels` → `plot`) means the split is wrong or the table is.
3. S4: is a plural command apart from its table's owner acceptable?  Alternative A instead?
4. S5: does `profile` above the importer hold up, and what is the command called?
5. S8: now, with the values point, or never?
6. What does this cost that the counts above do not show: more packages to find one's way among, more `depends`?

## A critical review (2026-12-06)

Read against the code as it is on 2026-12-06 (`nch packages --points`, each `package.nim`'s `depends`, the imports).  The
facts the proposal gives check out where they were looked at (37 imports of `fit/time` from 8 packages; 57 files import
`user/session`; the four reach-up points).  The problems are with the kinds, and with what the splits buy.

### R1. The table of edges fails on today's packages in places the proposal does not list

Run the draft table over the packages the proposal calls single-kind, and some fail:

* **`segments`** is called "reference" (tables not made from rides).  But its efforts are made from rides (`make`,
  `match`), it contributes a section to `summary` (a view), and it imports `importer/[active, describe]`, `selection` and
  `tags/sport`.  Reference → view, reference → ingest stage (`selection`) and reference → domain type (`tags`) are all
  refused by the table.  It is a domain type without a command, or a component (R3).
* **`selection`** is called an ingest stage because it contributes to `importer/after`.  That hook is incidental: the
  selection is the user's state, read by `activities` (9 files), `climbs`, `segments` and `tags`.  Its kind is not
  "written at import"; it is closer to the spine (it belongs to the user, and every command with a selection uses it).
* **`web`** imports `user/session` (`web/view.nim`): resource → spine, refused.  And the table has view → view "for
  `web`'s pages" while the notes say `web` is a resource; one of the two is wrong.
* **`naming`** after S4 is "a library, with the ingest stage of S3": by section 1's own rule (an ingest stage is a facet
  only inside a domain type) that is a new package of two kinds.

So "7 mixed packages → 2" is a count of labels, not of checked facts; with these, it is nearer 5 after the splits.

### R2. The kinds mix two questions: what a package owns, and when it runs

"Ingest stage" says *when* tables are written (during import); "domain type" says *what the user manages* (a command, a
subject).  These are not one axis, so packages fall between them and need "facets" to fit:

* A domain type may have an ingest stage as a facet (`climbs`, `tags`), because a table's writer must be its owner.
* But an ingest stage may not have presentation as a facet: S8's `channels` → `plot` "needs a new edge".

That asymmetry answers question 1: the facet rule as written is an excuse, because it is applied where it helps and not
where it doesn't.  The principle under both is one rule about **ownership**: *the owner of a table writes it (the access
model) and presents it (S8)*.  Read that way, `channels`, `altitude`, `tags`, `climbs`, `ff` and `segments` are one kind,
**a component** (owns tables about activities; may write at import; may contribute frames and sections), and a domain
type is a component that also has a plural command and a subject.  Then:

* S8's `channels` → `plot` is an ordinary edge, not a hole in the table.
* `segments` fits without a label that its imports contradict.
* the table loses a row and a column, and the hard rules it states are the ones that matter: library uses nothing above
  it; resource knows no data; **a view knows no component** (the author's first wish).

### R3. The check the proposal wants does not need most of the splits

Look at what the draft table actually forbids.  The domain-type row allows everything except formats; the spine row
everything below it.  The rules that bite are on the low kinds: libraries, resources and views.  Today:

* the views (`map`, `plot`, `summary`, `calendar`) depend on `args`, `atomic`, `bundle`, `cache`, `db`, `subject`,
  `templating`, `ui`, `user`, `web`, and `calendar` on `fit` (only for `fit/time`).
* so after **S1 alone**, "a view depends only on libraries, resources, `subject` and `user`" holds and can be checked.

Benefit 1 of the proposal (the kinds declared and checked) therefore comes from S1 plus the check, not from S3 to S5.
Those are justified, if at all, by the reach-up points they remove and the leaks they close, and should be weighed on that
alone.

Also: **the kind could be derived rather than declared**.  Most of it is in the `Package` already: fragments or not,
commands or not, contributions to which points (a view's points, `importer/*`, `subject/subjects`).  A declared `kind` is
a second statement of facts that are there (one fact, one place); better to derive it, or to declare it and have the
test check the declaration against what the package does.

### R4. The reach-up points it removes are cheap; the packages that remove them are not

`names/rides` and `user/has` each have one contributor, are documented, and are listed by `nch packages --points`.  A
reach-up is the mechanism the rules provide for exactly this ("no command hides a cycle").  Removing two costs five new
packages (S4's three for one, S5's two for one), a rewritten rule in CLAUDE.md, and longer `depends`.  Two points are not
worth that by themselves.

### R5. S4: the reason given for where `landmark` lives is wrong (the conclusion holds)

The proposal keeps `landmark` in `places` because "`--from` and `--near` search your landmarks first, and those are used
low down (`near`, ...)".  `near` does not touch landmarks: it parses the option and leaves the name to be found "when the
command runs"; the search (`names/places`) is called by `activities` and `climbs`, which are high.  The real reason is the
**namers**: `names/activity.nim` imports `./landmarks` (a ride is named after a landmark it starts at or passes).  So
`landmark` must sit below `naming`, as proposed, but for that reason.

And there is a cheaper S3 that does not need S4: keep the namers in `names`, and make `names` contribute naming to
`importer/after` (`names` then depends on `importer`, `importer` stops depending on `names`; `activities` and `climbs`
already sit above both, so no cycle).  That gives "the spine uses no reference data" with no new package.

### R6. S5 has the cost the proposal flags in S4, unflagged

S4 is criticised because "a plural command no longer sits with the package that owns its table".  S5 does the same:
`nch users` adds and deletes users, whose table stays in `user`, and the command moves to `profile`.  If that is
acceptable for `users` it is acceptable for `landmarks`, and the other way round; the two should be decided together, as
one change to the rule in CLAUDE.md, or not at all.  On S5's merit: the only things below `importer` that a threshold
would matter to are none (`zones` and `profile` are imported by `ff` alone), so `profile` above the importer does hold
up.  But "a spine that views may use without seeing heart-rate zones" is not a gain that shows anywhere: no view imports
them, and the imports test already lets a check be per module.

### R7. S8: the frames are not quite as described

`activities/plotframes.nim` is the impulse frame, worked out with `ff` (`import ../ff/[calc, curve, impulses]`), and the
calendar shade of impulse is in `activities` too: those are `ff`'s data presented by `activities`, as the proposal says.
Moving them to `ff` is the same move as the channels'.  But S8 also needs "the activity's subject known below
`activities`", and putting the subject's name and description in the spine puts a view's vocabulary into the importer.
The subject registry could instead be keyed by a name (`"activities"`) that a frame states and the registry checks at
start, as points are checked by name now.  Whether that is acceptable is the real question of S8.

### Recommendations

1. **Do S1 and S7** (agreed; small, independent).
2. **Replace "ingest stage" and the facet rule by the component kind** (R2), and fix the labels of `segments`,
   `selection` and `web` before writing any check.
3. **Check the view rule after S1** (R3), derived from what packages do, not from a declared field.
4. **S3 as in R5** (naming contributes to `importer/after` from `names`), without S4.
5. **Hold S4 and S5**: keep `names/rides` and `user/has`.  Revisit them together, with the rule on plural commands, if
   `names` or `user` grows (power's FTP and zones, plan 5a, would be the moment for S5).
6. **S8 with the values point**, as the proposal says, once the component kind makes its edges ordinary.

What the counts do not show (question 6): each split makes the reader of a feature open one more `package.nim`, and some of
the new packages would be small (`time` is one file; `landmarks` would be the command, its parameters and `rides.nim`).  The one way to know whether that is a cost is to try one (S7, which moves
code into an existing package, does not test it; S3 as in R5 does not either), so the recommendation above adds no
package at all until there is a reason that is not the table's.

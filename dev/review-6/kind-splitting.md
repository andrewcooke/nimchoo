# Splitting packages along their kinds (a proposal, 2026-12-06)

A proposal, for a critical review before anything is decided.  The plan (`plan.md`) is on hold until this is settled.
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

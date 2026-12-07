# An activity's values (the design, 2026-12-06; plan step 3a)

What a package that knows something about each activity (or each climb, each model) offers the commands that list them,
so that a new figure needs no editing of the command that lists.  Decided with the author, one question at a time; the
first question's answer is **provisional**: the author is "as certain as I can be" but wants to try it before believing it
(so it is built small first, below).

Today `nch activities` knows its figures by hand, in four places: the range filters (`--distance`, `--active`:
`criteria.nim`, `ranges.nim`), the sort keys (`sorting.nim`), the columns (`table.nim`) and the totals of the last line.
`nch climbs` has its own hand-written keys (`gain`, `length`, `gradient`, ...).  A figure another package knows (the
total climbed, from `altitude`; a ride's time up a climb, from `climbs`; the impulse, from `ff`) cannot be offered at all
without editing `activities`.

## 1. What a value is (provisional)

A value is **declared once, by the package that knows it**:

* **name**: what is typed, `--ascent 1000m-`, `--sort ascent`, and the column's heading;
* **quantity**: a short fixed list (distance, duration, height, speed, count, ...), which says the unit, how a figure is
  printed and how a range of it is read (`500m-`, with the confirmation of a bare number that every input has);
* **better**: which end comes first when sorting (more climbed, less time);
* **help**: the line of `--help`;
* **total**: how the figures of the listed things add up on the last line: `sum` (distance, ascent), `max` (the biggest
  climb), or `none`;
* **how to get it**: SQL over the thing (`a.distance_m`), or a Nim function of one thing (section 2).

A package may declare several, each **named by hand** (not made by a rule from another: the names matter more than the
lines saved).  The author will polish names, help and totals as the interface settles: first ones are defaults.

**Per ride, or per item.**  Most values have one figure per ride (distance, ascent).  Some have one per *item* of the
ride: a ride's time up each climb it went up, that effort's rank among all efforts on the climb.  A per-item value is
declared once (`climb-time`, `climb-rank`, by `climbs`), with what its items are (climbs: by name, number, or
`selected`, read by the package that knows them) and the combinations that make sense for it (`min`, `max`, `sum`,
`count`).  Which items and which combination are said where it is used, so that there is one declaration and no
explosion of names:

* as a filter, the option is the value and its argument says how, then the range:
  `--climb-time min:selected -20m` (the rides whose fastest time on the selected climbs is under 20 minutes),
  `--climb-rank min:selected -3` (a top three on any of them);
* as a sort key, which is one word in a list (`--sort KEY...`), the value and its argument joined by a colon, as
  `tag:bike` is now: `--sort climb-time:min:selected`;
* where one combination is plainly the one (the fastest, the best rank) it may be the default:
  `--climb-time selected -20m`.

**Who defines what, in `--climb-time min:selected -20m`.**

* **The shape is the shared code's** (the values code in `subject`), written once for every per-item value: the
  argument is `COMBINATION:ITEMS`, split at the first colon; the combinations are one fixed list, defined there (`min`,
  `max`, `sum`, `count`); in a sort key the value's name comes first (`climb-time:min:selected`).
* **Each per-item value's declaration says which combinations it allows**, a subset of that list (`climb-time`: `min`,
  `max`, `sum`; `climb-rank`: `min`, `max`, as a sum of ranks means nothing), and may name a default (so
  `--climb-time selected` is `min:selected`).  A combination it does not allow is an error that names those it does.
* **ITEMS is read by the package that owns the items**: the shared code does not know what a climb is, so it hands the
  text after the colon (`selected`, `farellones`, `62`) to a reader in the declaration, which `climbs` supplies; it gives
  the set of climbs as SQL, or the sentence to say ("no climb has 'x' in its name"), as `--climbs` reads names now.

So `climb-time` is declared as:

    name:          climb-time
    quantity:      duration
    better:        less
    per item:      SQL for this ride's time on this climb (from the efforts)
    combinations:  min (the default), max, sum
    items:         climbs' reader of `selected`, names and numbers

and the shared code puts them together into one SQL expression for each ride ("the `min` of this ride's times, over its
efforts on the climbs ITEMS gave"), which filters and sorts as any other value does.

The rank is not stored: sorting by the time is the ranking (as dev/summary.md E has it).  "For each selected climb, the
ride where I was fastest" is one ride per climb, not one figure per ride, so it is not a value: it is a criterion
(section 4), and the design leaves room for it (steps 3e and 4).

## 2. Stored, or worked out when asked

**Everything is worked out on demand at first; caching is a switch on one value, later, when it proves slow.**

* A value given as SQL is worked out by the query that lists (distance, the times, the climbs' figures over the efforts
  `climbs` stores): nothing new is stored.
* A value given as a Nim function (one that needs the per-second series, which SQL cannot read: `ascent`, from the
  ride's altitude blended with the terrain; an average heart rate; the shape of a ride, TODO's "stored at import") is
  an **SQL function** of the thing's id, contributed to `db/functions` and registered in every session's connection
  (`ascent_m(a.id)`), so its value's SQL is like any other.  SQLite calls it only for the rows a statement looks at, and
  what it gives is remembered while the connection is open, so each thing's figure is worked out once however often the
  listing asks (to filter, order, show and total: three times for `nch activities`, 16 s against 3.9 s for `--all
  --sort ascent` over 1,121 rides, 2026-12-06).  (Built instead of the temporary table first planned, which would have
  had to know beforehand which things were in play.)  A search by such a value looks at every thing, so remembering does
  not help it: `ascent` is therefore also stored (`altitude`'s `ride_ascent`), filled by its step after an import, and
  the function gives the stored figure, else works it out (`--ascent 2000m-`: 3.9 s worked out, 0.04 s stored; the fill
  4.5 s once, 2026-12-07).
* **Cached** (`cache` in the declaration): the figures go into a permanent table instead, and only those missing are
  worked out.  The table is **the owning package's own**, with a column that says its unit (`altitude` owns
  `ride_ascent(activity_id, ascent_m)`): the access model and "a column says its unit" hold, at the cost of a fragment
  for each cached value (rare).  A cached value says what makes it stale (a terrain tile arriving, an FTHR changed: as
  `ff` deletes its impulses today).

This is the line the project already keeps: the inputs are stored, and a derived figure only when working it out on
demand is too slow or a query needs it (`distance_m`, the impulses, the climbs and efforts, the route's cells), while
what is cheap is worked out each time (the ranks, the blended altitude, the active time).  A claim that a value is too
slow comes with a measurement.

## 3. Bringing stored work up to date

The work that is stored today is brought up to date in three ways, each written for its case: after an import
(`importer/after`: `altitude`'s terrain, `names`, `climbs`), by the command itself (`nch climbs` calls `ensureClimbs`),
and by a hook a view calls before drawing (`prepare`: `ff`'s `ensureFirst`, `ensureSelected`).

**One extension point for it** (in the spine, beside `importer/after`, so that what contributes can; its name is to be
chosen).  A contribution says its name (`climbs`, `impulses`, `terrain`, `names`), how much is missing (an SQL count:
rides not looked at, impulses lacking) and how to work it out, with progress.  It is called:

* after every import, every contribution, in dependency order (as `importer/after` is now);
* by a command before it reads, only those it needs: a value's declaration says what it needs (`climb-time` needs
  `climbs`; the impulse value, `impulses`), so `nch activities --sort climb-time:min:selected` brings the climbs up to
  date without `activities` knowing climbs.

The `prepare` hooks of the views and the direct `ensure*` calls go.  **`importer/after` stays**, shrunk to what needs the
ids of what was just imported and would be wrong done again later: `selection` (the new rides become the selection) and
`climbs` (the climbs of the new rides become the climbs selection).  An import runs the new point, then `importer/after`.

The hard cases, sketched so that the design does not shut them out (not built here):

* **the impulses**: their inputs are the user's thresholds, the models and the tags.  "Missing" is a query per selected
  model (activities without an impulse for it); a change of FTHR or zones deletes them, as now, and so makes them missing.
* **segment detection** (across rides): "missing" is the rides not yet looked at (`climbs_done` today); a new segment
  is matched against earlier rides inside the work, as now.
* **best times over fixed distances** (summary.md C, step 3e): a per-item value (the items are the distances), cached,
  its work a contribution; the first new user of caching.

## 4. Criteria

**Values give the range filters; the other criteria stay as they are.**  `--distance` and `--active` become two values
(declared by `activities`, below), and every new value brings its own range option.  The time (`--dates`, `--after`,
`--before`), text (`--names`, `--starts`, `--paths`, `--tags`), place (`--from`, `--near`, `--radius`) and GPS filters are
about the activity itself and stay written where they are.  `--climbs NAME...` ("went up one of these") is membership,
not a number, and stays a contribution to `activities/criteria`; so would "the fastest ride on each selected climb".

## 5. Who owns the list, and naming a subject

**The registry `subject` defines the point of values; a value names the subject it is for by a string**, as the views'
frames do now (`climbs` contributes map frames for `"activities"` without depending on `activities`).  So `altitude`
declares `ascent` for `"activities"` without depending on `activities`; the climbs' hand-written keys (`gain`, `length`,
`gradient`, ...) become values of `"climbs"`, which gives the climbs range filters and sorting from the same mechanism;
`nch ff` could have values too.  The importer is in the spine, below the registry, so its figures (distance, active,
elapsed) are declared by `activities`: they are the activity's own columns, which it reads now.

A subject named by a string can be misspelt, and a contribution for `"activitys"` would be read by nobody: **every
contribution that names a subject is checked against the subjects registered** (frames, sections, shades and values),
as points are checked by name.

## The order of the work

1. **3b** (done 2026-12-06): each activity package presents its own data.  The frames move to their packages (`ff` the impulse frame and
   shade, `altitude` the altitude frame, the readings' frames to `series` or the package that shows them), contributed
   by subject name; `activities` stops depending on `altitude` and `ff`.  With it, the check of subject names.
2. **Values, per ride** (decided with the author 2026-12-06: C3, a value used to filter or sort is a column too; K1, values
   are figures, and the keys that are not (`start`, `tag:PREFIX`, the climbs' `name`) stay hand-written beside them; R1,
   every value takes `latest~10%` and `previous~10%`.  `activities`' values done 2026-12-06: `subject/values.nim`,
   `ui/quantity.nim`, `activities/activityvalues.nim`; a `Session` carries the registry's contributions, so that a
   selection's kept order can name a value of any package): the point in `subject`; `activities` declares distance, active and elapsed from it, and its
   range filters, sort keys, columns and totals are made from the values; `climbs`' keys likewise (done 2026-12-06).
   Then `ascent` (`altitude`, a Nim function, on demand) as the first value from another package, with a measurement of
   how long it takes over every ride: done 2026-12-06 (`altitude/ascent.nim`: the blended altitude smoothed by 10 m
   more, its rises added up; about 3.4 ms a ride, 3.9 s for every ride, so stored after an import since 2026-12-07; the
   choice of smoothing is in the module).
3. **The try-out of per-item values**: `climb-time` and `climb-rank`, one combination first, used for real before the
   rest is generalised (section 1 is provisional).
4. **The point that brings stored work up to date**, replacing `prepare` and the `ensure*` calls, `importer/after`
   shrunk.
5. **3c**: the `impulse` and `zones` sections (`ff`), then `users --edit --sections NAME...` and `--clear-sections`.
6. **3d**: the statistics (summary.md B), as values.
7. **3e**: best times over fixed distances, cached per-item values, with their ranks.

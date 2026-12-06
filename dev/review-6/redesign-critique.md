# The redesign, opposed (2026-12-06)

An adversarial reading of `dev/redesign.md`: what it assumes without support, where it is wrong about the code, and
what it leaves out.  The author asked for it; it is written by the same session that wrote the redesign, so it is
not an independent reading, and the author should weigh it as such.

## In short

The redesign is two good ideas and two doubtful ones.

* **Good:** the neutral ride (section 1), and one scheduler for derived data (section 2).  Both answer problems the
  review measured.  The scheduler is harder than the redesign says.
* **Doubtful:** frames as SQL (section 3), and replacing the package graph with layers and lists (sections 5 and 6).
  These are the parts that answer the author's complaint about callbacks.  They rest on a count that is wrong, they
  move logic into a place the compiler cannot check, and they leave the cheap alternative untested.

The redesign does not compare itself with that cheap alternative: making today's wiring visible
(`dev/structure-critique.md`, 2A and 2B).  Until that is tried, the case for sections 3, 5 and 6 is not made.

## 1. A wrong count (section 3)

The redesign says "most of the 23 procedure-typed fields go" when frames become SQL.  The 23 are:

| where | how many | a frame? |
|---|---|---|
| `download/fetch.nim` | 4 | no |
| `editable/editable.nim` | 5 | no |
| `web/view.nim` | 4 | no |
| `core/keys.nim` | 2 | no |
| `names/rides.nim` | 2 | no (a reach-up) |
| `calendar/frames.nim` | 2 | yes |
| `importer/after.nim`, `importer/channel.nim` | 2 | no (pipeline) |
| `subject/sort.nim`, `user/has.nim` | 2 | no |

Two of them are frames.  The frames' procedures are named types (`MakePlot`, `MakeActivityPlot`, `MakeFrame`,
`ReadSection`, `MakeCalendar`), which the count did not include.  Frames as SQL would remove those, and the scheduler
the `prepare` fields; the rest stay.  The claim has to be restated with the right count, and the gain is smaller than
it reads.

## 2. Frames as SQL: much of what a frame does is not SQL (section 3)

Take the frames that exist and ask what their SQL would be.

* **The channels of an activity** (`activities/activityframes.nim`):
  * The readings are packed blobs: bytes, words, LEB128 increments.  SQL cannot read them without a function of our
    own registered in SQLite (`db/functions.nim` has some, for cells).  A function in SQL is a procedure called from
    text: the callback is still there, now harder to find.
  * `breakAt` puts a NaN between readings either side of a break.
  * The cadence of a run is doubled, and the device's doublings are undone (`channels/cadence.nim`).
  * The altitude is the blend of the device and the terrain (`altitude/blend.nim`).
  * The distance along positions is the fallback when there is no device distance.
* **Fitness and fatigue** (`ff/curve.nim`): a sum of decaying lumps evaluated at the days wanted.  In SQL that is a
  join of every day with every earlier lump, or a recursive CTE: slow, or unreadable, or both.
* **The map's routes and climbs:** the GeoJSON could come from SpatiaLite (`AsGeoJSON`), but the drawing is the hard
  part (point 5).
* **The summary's sections:** each gives several *forms*, widest first, as lines in markup ranked by style
  (`summary/sections.nim`, dev/summary.md).  "Rows of cells" is not that shape.  Either the summary loses its forms,
  or a section stays a procedure.

The redesign's answer, "where the work is not SQL, a derivation writes a table first", does not fit most of these.
Their inputs are parameters of the request: the period, the selection, the activity picked, the model, the window's
width.  A table for each combination is a cache with no bound, and its invalidation is the scheduler's hardest case.

**What survives:** the calendar's instants, its shades of totals, `user/has`'s counts, the sort keys and the criteria
can be SQL.  These are small, and they are already near SQL.

## 3. SQL is not more readable than a procedure, and it is less checked (sections 3 and 5)

The complaint is that the wiring cannot be followed.  The redesign trades a procedure the compiler checks for SQL text
it checks only for names of values:

* a column misspelt, or a shape returned wrongly, fails when the query runs, not when it is compiled;
* "go to definition" does not work inside a string;
* CLAUDE.md prefers what the compiler checks over convention.

A query is readable in place only if it is short.  The frames listed in point 2 would not be short.

## 4. The scheduler is a build system, and the redesign treats it as a table (section 2)

`derived(name, version, key)` records that something was done.  It does not record what it was done *from*.  Staleness
needs that, and the inputs are many:

* **Impulses** depend on the readings, the stretches, the user's thresholds, the model's values and its tag patterns,
  and the tags of each activity.  Today a trigger deletes them when the thresholds change.  The redesign calls that "the
  version of the input" without saying how a version of a row of `user_profile`, or of a tag, is kept.
* **Segment detection** runs across a user's activities.  A new ride can make a segment, change one or end one.  Its
  key is not an activity, and "missing" is not a query over keys.
* **Derivations depend on each other:** names need routes, climbs need terrain, segments may need climbs.  The
  scheduler needs an order, which is a graph of derivations: the package graph comes back inside `derive/`.

The usual answer is hashing inputs (Salsa, Bazel, make with content hashes).  That is real machinery, which the
redesign calls "the one new piece" without sizing it.  It should be designed on the two hardest cases (the impulses
and segment detection) before it is claimed to replace `importer/after`, `climbs/work` and the trigger.

## 5. The map moves domain knowledge into the renderer (section 4)

The redesign says the cost of two-way separation is that the map's drawings become "renderer features chosen by style
names".  Look at what those drawings know:

* routes are spread as threads, each offset by an amount of its own (`activities/map-routes.js`);
* climbs are placed beside the outermost thread, through a value the routes share (`ctx.shared.routesSpreadM`);
* the heat has levels by zoom.

A renderer that offers "threads" and "placed beside the threads" knows what a route and a climb are, by other names.
That breaks the rule the redesign says it strengthens: a view knowing no domain type.  The honest choices are:

* keep the scripts with the domain (today, one-way separation);
* accept a renderer that knows routes;
* give up the drawings.

The redesign should say which, not call it a cost of the map alone.

## 6. The layers leave out what exists (the shape)

* **Things made by hand:** users, ff models, landmarks and tags are named, edited objects (`dev/editable-objects.md`).
  They are neither components of an activity nor derived.  They have no layer.
* **Reference data:** the GeoNames places and countries are loaded, not derived from rides.  No layer.
* **Subjects, selections and the steps of a search** (`subject/`): no layer.  They sit between the domain and the
  views.
* **Resources:** the web server, its workers, the cache, downloads, the log, the bundled files and the themes.  No
  layer.
* **Within a layer:** may `derive/climbs` import `derive/segments`?  May one component read another?  The redesign does
  not say.  If yes, each layer needs a graph of its own.  If no, the order of derivations cannot be expressed.

Nine layers become twelve or more once these are placed, and the rule "a layer imports only those above it" gains
exceptions.

## 7. Thin commands need a fat layer below them (section 6)

`nch activities --climbs NAME --sort np` composes the criteria of three domain modules.  "Impulse of the selected
activities" joins ff with the selection.  The redesign forbids that logic in commands ("no SQL, no arithmetic"), and
forbids it in views.  So it lives in a layer below the commands that knows every domain module.  That is what
`activities` is today: the facade with 23 dependencies the review called a hub.  The redesign moves the hub; it does
not remove it.  It should name the layer and say what it may know.

## 8. The lists are shotgun edits (section 5)

A new domain thing (detected segments, say) adds a line to `derive/all.nim`, to `frames/all.nim` for each view it
appears in, perhaps to a list of components and a list of subjects.  That is four or five edits in four or five
places, against "one fact, one place".  Today it is one `package.nim`.  The redesign's own reason for lists (they can
be read) holds; its cost is not stated.

## 9. Assumptions without evidence

* **"Drop-in was not worth the indirection it costs."**  The review measured the indirection on three changes; it did
  not measure what drop-in saved.  The package rules caught real cycles and real table writes (dev/PACKAGES.md, the
  cycles table).  Some of that protection is in the authorizer and the import test, not in drop-in, and the redesign
  keeps it only partly ("one writer per table").
* **"Most of the indirection goes."**  No path is traced in the new design.  `nch plot activity` would go: command,
  `frames/all.nim`, a frame's SQL, a custom SQL function for the blobs, perhaps a derived table and its derivation.
  That is not obviously shorter than today's eight steps.
* **"Each migration step is worth doing alone."**  Step 3 (frames as SQL) needs the blobs readable from SQL first, and
  the summary's forms decided; neither is in the list.

## 10. What the redesign should have compared itself with

The cheapest answer to "opaque callbacks" is to make them findable:

* `nch packages --points` printing the file, line and proc of each contribution;
* every contribution named on one line of its `package.nim`.

That costs a day.  If it answers the complaint, sections 3, 5 and 6 of the redesign have no problem left to solve.
If it does not, the author will know which callbacks still hurt, and the redesign can be aimed at those.

## What I would change in the redesign

1. **Restate section 3** with the right count, and narrow it to the frames that are queries already (the calendar's
   instants and totals, counts, sort keys, criteria).  The channel, curve, map and summary frames stay procedures over
   a shape.
2. **Design the scheduler on its two hardest cases** (the impulses with their inputs, and segment detection) before
   claiming what it replaces.  Say how inputs are versioned, and how derivations are ordered.
3. **Choose for the map** among the three options of point 5.
4. **Place what has no layer** (point 6), say what may import what within a layer, and name the composing layer of
   point 7.
5. **Put the cheap alternative first**: make today's wiring visible, then decide on sections 3, 5 and 6 with what it
   shows.

Sections 1 and 2 stand: the neutral ride, and one place for work done on demand.  They are also the steps that the
review recommends anyway.

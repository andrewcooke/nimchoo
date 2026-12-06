# Kinds of package and kinds of extension point (2026-12-06)

An analysis, not a decision: what the packages and their extension points are, classified by their properties, for the
reconsideration of the package structure (the author's questions: `dev/structure-review.md`).  Taken from
`nch packages`, `nch packages --points`, `nch db` and the `depends` of each `package.nim` on 2026-12-06 (42 packages,
14 points).

## 1. Packages

Columns: **T** owns tables; **I** writes at import; **C** command (P plural, S singular); **Sj** is a subject (a
thing views show); **Sel** has a selection; **V** is a view; **D** points it defines; **K** contributions; **X** the
outside world (network, files, server, cache); U/B uses / used by.

| package | T | I | C | Sj | Sel | V | D | K | X | U/B |
|---|---|---|---|---|---|---|---|---|---|---|
| ui geo fold lookup atomic bytes hashing warnings profiling templating child childasync version args zip xlsx | | | | | | | | | (atomic, child, zip: files, processes) | |
| near, editable | | | | | | | | | | 4/3, 3/1 |
| db | | | S | | | | | | the file | 6/17 |
| cache, log, bundle, themes | | | S (cache, log) | | | | | | the cache | |
| download | | | | | | | | | network | 5/3 |
| fit | | | S | | | | | | FIT files | 6/8 |
| user | ✓ | | P | | | | 1 | | | 3/15 |
| importer | ✓ activity, file, route, track, ... | ✓ | S | | | | 2 | 1 | files | 12/8 |
| channels | ✓ | ✓ steps | | | | | | 1 | | 6/2 |
| altitude | ✓ | ✓ after | | | | | | 1 | network | 9/2 |
| selection | ✓ | ✓ after | | | ✓ (the activities') | | | 1 | | 4/4 |
| tags | ✓ | ✓ steps | P | | | | | 1 | | 9/3 |
| names | ✓ GeoNames, landmarks | (read by importer) | P | | | | 1 | | network | 10/3 |
| segments | ✓ | | | | | | 1 | 1 | | 10/1 |
| climbs | ✓ | ✓ after | P | ✓ | ✓ | | | 11 | | 21/0 |
| ff | ✓ | | P | ✓ | ✓ | | | 7 | | 14/1 |
| activities | **none** | | P | ✓ ×2 | (uses selection's) | | 1 | 19 | | 23/1 |
| subject | | | | | | | 1 | | | 3/9 |
| summary, calendar, plot, map | | | S | | | ✓ | 1, 3, 1, 1 | (plot, map: web/pages) | | |
| web | | | | | | | 1 | | server | 10/2 |

Kinds (better called **roles**):

1. **library**: no state, no command (the first rows).
2. **resource**: owns one place outside the data: database file, cache, log, network, bundled files, server (db,
   cache, log, download, bundle, themes, web).
3. **format**: knows a file's layout (fit; xlsx, zip).
4. **spine**: owns the tables everything refers to, and runs the import (importer; user, which every selection and
   file refers to).
5. **ingest stage**: writes its tables during import, no view of its own (channels, altitude, selection; tags in part).
6. **reference data**: tables not made from rides (names' GeoNames; segments in part).
7. **domain type**: a thing the user manages and the views show: plural command, subject, selection, contributions to
   views (climbs, ff; tags, names, user without views).
8. **view**: defines a frame point, reads the subjects, singular command, knows no domain type (map, plot, calendar,
   summary).
9. **registry**: holds an open list (subject).

Findings:

* **A package plays several roles.**  climbs is ingest stage, domain type and reference data (segments are climbs);
  names is reference data, domain type (landmarks) and a library of the importer.  The packages with most uses and
  contributions are those with most roles.
* **`activities` is a facade**: it owns no table.  The activity's data are importer's, channels', altitude's, tags'
  and selection's; `activities` composes them for the user.  It is already a "command package at the top", except
  that climbs is above it.
* **`fit/time` is a library in the wrong place**: activities, altitude, calendar, channels, climbs, ff and segments
  import `fit` only for it.  "Depends on fit" mostly means "needs dates".

## 2. Extension points

| point | definer's role | contributors' role | when | carries | contributors | generic |
|---|---|---|---|---|---|---|
| plot/frames | view | domain types | read | series over time | many | ✓ |
| map/frames | view | domain types | read | GeoJSON and a style | many | ✓ (a web format) |
| calendar/frames | view | domain types | read | instants, a line | many | ✓ |
| calendar/shades | view | domain types | read | a value per interval | many | ✓ |
| calendar/days | view | activities | read | instants | one, in practice | half |
| summary/sections | view | domain types, segments | read | lines in markup | many | ✓ |
| importer/steps | spine | ingest stages | write, per file | FIT fields wanted, a writer | many | ✗ (FIT's names) |
| importer/after | spine | ingest stages | write, per import | the new activities | many, ordered | ✓ |
| subject/subjects | registry | domain types | read | name, default, count | many | ✓ |
| segments/kinds | reference | climbs | read | how a kind is described | many possible | ✓ |
| web/pages | resource (server) | views | read | commands and options allowed | many | ✓ |
| activities/criteria | facade | climbs | read | an option and its SQL | few | ✗ |
| names/rides | domain (landmarks) | activities | read and write | two procedures | **exactly one** | ✗ |
| user/has | spine (user) | importer | read | a count and a name | few | half |

Kinds:

* **presentation** (6): data pushed up to a view, as a primitive it draws without knowing who made it.  This is
  what keeps the types apart.
* **pipeline hook** (2): code run while the spine writes.
* **open variant** (3): an open sum type, a list the definer goes through without knowing its members.
* **reach-up** (3): a command that lives low needs something from above; exists only because no command may hide a
  cycle.  Carries procedures or SQL, specific to one pair of packages.

## 3. Correlation

| | presentation | pipeline | variant | reach-up |
|---|---|---|---|---|
| defined by | views | spine | registry, reference, server | low plural commands (facade, landmarks, users) |
| contributed by | domain types | ingest stages | domain types, views | whatever is above the command |

Nearly diagonal: each kind of point is defined by one role and contributed by one other.  Reach-up is the only odd
column: **3 of 14 points**, not "many" (the earlier guess).  The other 11 would exist in any design that keeps the
types apart.  Moving commands to the top would remove the 3, at the price of a package that imports everything.

## The use cases

* **Power meters fit.**  Power is already a channel.  A `power` package: `importer/after` (normalised power, ... into
  its table), `plot/frames`, `summary/sections`, `calendar/shades`, and `activities/criteria` to choose rides by
  power.  Nothing else edited, unless ff should take impulses from power (ff depends on power, or ff defines an
  `ff/impulses` variant point).
* **An ASCII plot fits.**  `PlotFrame` gives `Series` of points, plain data, so another plot package could draw the
  same frames, depending on `plot` as a library.  But the point lives in the web view's package; it would be better
  in a package of its own.  An ASCII *map* fits worse: `map/frames` carries GeoJSON, not a primitive.
* **A new file type is chaos, in two places**: the spine (the importer imports fit in 16 files) and
  `importer/steps` (named by FIT fields).  Elsewhere fit is reached through `fit/time`, which can move.  The fix
  would be a neutral record of a ride (channels by meaning, not by FIT name) that a format package produces and the
  stages read: `importer/steps` is the one non-generic pipeline point.

## 4. The mechanism (a focused review)

What it is: a `Package` constant in each `package.nim` (`depends`, `fragments`, `commands`, `defines`, a
`contributes` proc); `registry.nim` generated, importing them in dependency order; the build refuses cycles, missing
packages, a name used twice and a contribution to a point nobody defines; tests check imports against `depends` (both
ways) and the registry's staleness; SQLite's authorizer enforces tables at run time; a contribution's type is checked
when compiled and erased between.  All sound; the problems are what it cannot say.

Problems:

1. **The separation of types is not checked directly.**  "A view knows no domain type" holds because the domain
   packages depend on the views, so the other way would be a cycle.  A new view that nothing depends on yet (an ASCII
   plot) could import `activities` and be accepted.  Roles are declared nowhere.
2. **One kind of edge for four relations**: uses as a library, reads its tables, contributes to its point, is above
   it.  From the views, climbs, ff, activities and segments import only `frames` (and `geojson`, `sections`,
   `blocks`), but are tied to all of map, web and templating.  The contract is split from the implementation by
   module, not by package.
3. **A point's contract lives in its implementation's package** (`PlotFrame` in `plot`, beside the web page).
4. **Cardinality and order are implicit**: `names/rides` asserts one contributor when called; `importer/after`
   runs in dependency order (right, but unsaid); `priority` in `core/extension.nim` is used by nothing.
5. **`fit/time` is in the wrong package** (part 1).
6. **The three reach-up points**: procedures with one contributor, to get round the rule on cycles.

Options:

* **A. Declare roles and the edges allowed between them**: a `role` in `Package` (the highest it plays) and one
  table in `core` of which role may depend on which (a view: libraries, resources, registries; never a domain type).
* **B. Separate contract from implementation.**  B1: each point's types in a package of their own (`plotframes`, ...;
  about six more packages).  B2: a second edge, `contributesTo: @["map"]`, allowing an import of only the module that
  declares the point (checked by the imports test).
* **C. A point says its cardinality** (`exactlyOne`, checked when built) **and order** (`after:` where it matters);
  delete `priority`.
* **D. Reach-up**: D1 keep and declare them as such (visible in `nch packages --points`); D2 command packages at
  the top (as `activities` nearly is).  At 3 of 14, D1.
* **E. Move `fit/time`** to a library.

A mini-language: not a syntax for `package.nim` (already short; macros are discouraged); the architecture's rules
are a table, not a language (A); frames as queries (calendar instants, shades are nearly SQL) is worth a look later.

Recommendation: A, B2, C and E.  They make the separation of types something the build checks, and the ASCII plot
easy.  The FIT spine is a separate question (a neutral record of a ride).

## 5. Existing approaches (from memory, not searched)

Our mechanism is a static, compile-checked version of Eclipse's extension registry.

**Module systems: what may see what.**

* **OSGi** (Java): bundles with a manifest (`Import-Package`/`Export-Package`: the rest is hidden); services
  registered and looked up at run time; Declarative Services declares registrations and a cardinality per reference
  (`1..1`, `0..n`); `service.ranking` is our unused `priority`.  Interfaces go in a separate API bundle (our B1).
  Its strength is hiding and versions; its cost, everything dynamic, which we do not need.
* **JPMS** (Java 9): `module-info.java` with `requires`, `exports`, `provides X with Y` / `uses X`, `ServiceLoader`;
  static and compiler-checked like ours; `exports ... to m` limits who sees a package (close to B2).
* **Eclipse extension registry**: `plugin.xml` declares extension points (with a schema) and extensions, read without
  loading code.  Our design.  Its lesson: points multiply (thousands), and finding who contributes what becomes the
  problem, so `nch packages --points` matters.
* **VS Code `contributes`**: declarative JSON; the host draws everything from data.  Presentation primitives taken
  all the way.
* **Python entry points, Rust `inventory`/`linkme`, Linux initcalls**: the linker or installer collects
  contributions, with no central list.  Our checked-in `registry.nim` is the visible version.

**Architecture rules: what may depend on what (option A).**  ArchUnit (Java), import-linter (Python: "layers",
"forbidden" contracts), dependency-cruiser (JS), Bazel `visibility`: rules about edges as data, checked by tests or the
build, apart from the modules.  import-linter's layers are our role table almost exactly.

**Shapes that match our kinds.**

* **Ports and adapters** (hexagonal): the core defines ports, adapters at the edge implement them; a file format is
  an adapter and the neutral ride record the port.  ffmpeg (demuxers), GDAL (drivers), GStreamer do this for formats;
  GDAL's drivers are the closest analogy for FIT, GPX, TCX.
* **Entity-component-system** (games): an entity is an id, each system owns its components.  Our activity exactly:
  `activity` the id (the spine), channels, altitude, tags, climbs its components, `activities` the facade that
  queries across them.
* **Grafana's data frames, the grammar of graphics**: sources emit frames, panels draw any frame; our presentation
  kind.  Our views have a frame type each, which is fine; `map/frames` is the exception, carrying GeoJSON text.
* **ML functors, Haskell type classes**: typed, compile-time extension without erasure; generated wiring is the
  practical form for 42 packages.

| our part | its usual name | we have it |
|---|---|---|
| `package.nim`, `depends` | manifest, `requires` | ✓ |
| extension points, contributions | Eclipse extension points, VS Code `contributes` | ✓ |
| contract apart from implementation | API bundle, `exports ... to` | by module only (B) |
| allowed edges between roles | import-linter layers, ArchUnit | ✗ (A) |
| cardinality and order | DS cardinality, service ranking | ✗ (C) |
| format adapters, a neutral record | ports and adapters, GDAL drivers | ✗ (the FIT spine) |
| the activity as id and components | ECS | ✓ |
| hiding a package's internals | OSGi or JPMS `exports` | ✗: any module of a dependency may be imported |

The last row is a gap not in part 4: **B3**, an `exports:` list in `Package` (the modules others may import),
checked by the imports test.  It makes the split of contract and implementation visible without new packages, and
B2 becomes a special case of it.

Still to decide: which of A, B (B1, B2, B3), C and E to take forward; the FIT spine apart.

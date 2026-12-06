# A redesign from zero (2026-12-06)

A sketch, not a decision: how nimchoo would be structured if it were started again, written after the critical review
of the package structure (`dev/structure-critique.md`).  The author asked for the radical answer, rather than changes to
what exists.  The last section says how to move towards it without a rewrite.

## What it keeps from the author's wishes

* **A view knows no domain type.**  A plot does not know heart rate from altitude.  Here this goes further: a domain
  module does not know the medium either (no JavaScript, no hex colours).
* **Fewer opaque callbacks.**  Where one part plugs into another, the plug is data that can be read in place (SQL, a
  record of labels), not a procedure to be followed.
* **Functional, and the database does database work.**  Pure functions between the edges, effects at the edges,
  SQLite and SpatiaLite underneath.

## The shape

```
core/        types, errors, markup, theme, the command line's modes (as now)
ride/        the neutral ride: time, positions, readings by meaning, breaks
  fit/ gpx/  readers: bytes -> Ride.  Pure.  Nothing else knows a format.
store/       SQLite + SpatiaLite; one group of tables for each component
components/  what an activity has: track, channels, tags, terrain, ...
derive/      what is worked out: climbs, segments, impulses, power, names
shapes/      the frame types: series, features, days, rows, blocks
render/      terminal text, terminal chart, web page
commands/    one thin file per command, at the top
```

A layer imports only the layers above it in this list.  A test checks that, as import-linter does for Python.  The
layers replace the graph of about forty packages and their `depends`.

## 1. The activity is an id and its components

Every component is a table keyed by `activity_id`, written by its own module: the track, the channels, the tags, the
terrain, the breaks.  This is what the code already is underneath; here it is stated.

The FIT and GPX readers produce a `Ride`, never rows.  The `Ride` holds:

* the time type (now `fit/time`);
* the positions;
* the readings, named by meaning (`ChannelKind`), not by any format's field names;
* the sport, by a neutral name;
* the timer's segments and the breaks.

A format is an adapter.  FIT's own knowledge (sessions, timer events, `enhanced_speed` before `speed`, the profile)
stays in its reader.  The importer writes a `Ride` into the components and knows no format.

## 2. Derived data is declared, and one scheduler runs it

Each derivation is a record:

* a name and a version;
* what it reads (tables) and what it writes (a table);
* its scope: per activity, per user, or across a user's activities (segment detection: a new ride can change
  segments that already exist);
* a pure function that does the work, with the reading and writing at its edges.

A table `derived(name, version, key)` records what is done.  One step, "bring up to date", runs what is missing or
stale: after an import, and before a view that reads a derived table.  It replaces:

* `importer/after` (selection, terrain, climbs);
* `climbs/work.nim`;
* ff's `ensureFirst` and `ensureSelected`, passed as `prepare` in four frames;
* the trigger that deletes impulses when the thresholds change (the thresholds become an input, and the version of
  the input makes the derived rows stale).

This is the "on-demand activity work" that dev/PACKAGES.md deferred, built once.  It is the one new piece of machinery
in the design.

## 3. A frame is a query, not a callback

A domain module gives its frames as SQL that returns one of the shapes, with a few labels:

| view | shape | columns |
|---|---|---|
| plot | series | `t`, `series`, `value` |
| calendar | days | `day`, `value` |
| map | features | `geometry`, `properties` |
| summary | rows | the cells of a table, or lines in markup |

The labels are a name, a summary, a unit, theme style names, whether it is shown unless told otherwise, and which
subject it belongs to.  Where the work is not SQL, a derivation writes a table first and the frame queries that.

A frame can be read where it is written and run in the SQLite shell.  Most of the 23 procedure-typed fields go, and
so does the eight-step path from `nch plot activity` to a heart-rate series (`dev/structure-critique.md`, problem 2).

## 4. The separation goes both ways

* Views and renderers know only the shapes.  The layer rule enforces it: they cannot import a domain module.
* Domain modules know the shapes, not the medium: theme names, not colours; no scripts.

The cost is the map.  Its special drawings (routes as threads, climbs placed beside the outermost thread, the heat's
levels) become features of the renderer, chosen by style names, instead of scripts that the domain packages ship.

## 5. Lists are written out

```nim
# derive/all.nim
const derivations* = [climbs.derivation, segments.derivation, impulses.derivation, power.derivation]
```

`frames/all.nim` and `ride/formats.nim` are the same.  Each is a list a person reads, checked by the compiler; a new
module adds one line.  This replaces the generated registry, `Package`, `Contribution` and the type erasure in
`core/extension.nim`.

## 6. Commands are at the top, and thin

Each command parses its arguments, then queries, derives or changes data, then renders.  Commands may import anything
below them, so there is no reach-up point: `names/rides`, `user/has`, `calendar/days` and `activities/criteria` go.

The objection to "one package that imports everything" is that it gathers logic.  A command layer that holds none does
not.  A test can check that a command file holds no SQL and no arithmetic beyond its arguments.

## What it gives up

* **Drop-in packages.**  A new module edits one list per layer.  With one user and a source build, drop-in was not
  worth the indirection it costs.
* **Rules per package on who writes which table.**  They become rules per component or derivation (one writer per
  table), still enforced by SQLite's authorizer.
* **Logic out of SQL.**  More of it is in SQL text, which suits "let the database do database work", but those
  queries need tests of their own.

## What it keeps

The importer's algorithms, the per-activity arrays, the markup, the theme, the modes parser, the steps of a search,
the selection (a component of the user), SQLite with SpatiaLite.

## A rewrite, or a target

Not a rewrite: almost every algorithm survives, and the code can move towards this in steps that are each worth doing
alone.

1. **The neutral ride** (`dev/structure-critique.md`, 1A): `ride/`, the readers below the importer, `fit/time` moved.
2. **The scheduler of derivations**: first for the impulses and climbs, then the others.  Segment detection is built
   on it.
3. **Frames as SQL**, one at a time: the calendar and the summary first (they are nearly SQL already), then the plot,
   then the map (with its renderer features).
4. **Commands lifted to the top**, each as it is next touched.

When those are done, the extension mechanism has little left to do, and what remains of it becomes the lists of
section 5.

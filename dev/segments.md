# Segments: named stretches of road with efforts, climbs a kind of them (the design, 2026-12-03)

Each step is built only with the author's approval.  Step 1 approved 2026-12-03.

## Why

The summary's key part is the ride's efforts and their ranks (dev/summary.md, parts D and E).  The ranks by period and
at the time (E) are queries over efforts; written now they would live in `climbs`, against `sector`, and move when
segments other than climbs come (made by hand, the long climbs found whole).  So segments become general first, as a
move with little new behaviour, and the ranks are written once, for every kind (the author agreed, 2026-12-03).

## Words

* **segment**: a named stretch of road that rides are matched to, with **efforts** (a ride's passes over it) and their
  ranks.  `sector`, the word for it until now, goes from the code (the author does not like it; it is free for an
  internal use, should one need a word).
* **A file, package or type called `segment(s)` is always this.**  "segment" stays in its own fields' meanings where it
  is only a word: line segments (`geo.pointSegmentDistance`), a path's segments in an address (`web/request`), the
  `segments` of SpatiaLite's `ST_Buffer`.  The FIT timer's segments, which had the type `Segment`, become
  `TimerSegment` (`importer/extract`).

## Kinds: an extension table, no kind column

A segment's kind is the extension table that holds it.  `segments` has what every segment has; `climbs` has `climb`:

```sql
create table segment (id integer primary key, length_m real not null, name text, name_n ..., manual ...,
                      retired ..., route blob, found_epoch integer) strict;
create table climb (segment_id integer primary key references segment(id) on delete cascade,
                    gain_m real not null, gradient_pct real not null, category text) strict;
```

* `nch climbs` reads `segment join climb`.  `climbs` makes a climb by calling `segments` to insert the segment (only
  the owner writes its table), then its own row, in one transaction; deleting a segment deletes its climb by cascade.
* In Nim, composition: `segments.Segment` (id, name, length, route ...); `climbs` holds one with gain, gradient and
  category (today's `ClimbInfo`).
* Not a kind column: it would say the kind twice (the column and the row could disagree), and a check of its values would
  list kinds `segments` does not know.  Not nullable climb columns in `segment`: `segments` would own columns only
  `climbs` writes, which the access model forbids.
* A segment with no kind, or with two, is not prevented by SQL: the invariants (`tests/support/invariants.nim`) check
  that every segment has one (while there is one kind: a row in `climb`).
* `segments` needs nothing of the kinds in step 1 (matching, ranks, renaming and retiring work on ids).  When the summary
  shows the efforts on any segment (step 3), it defines a point `segments/kinds`: a kind's name and how its segments are
  described (their cells); `climbs` contributes.

## Step 1: the move (three commits, the tests passing in each)

* **1a, the words**: `sector` becomes `segment` in the tables (`segment`, `segment_gate_cell`, `segment_name_number`,
  `effort.segment_id`, `climb_selection.segment_id`) and the code; the importer's `Segment` becomes `TimerSegment`.  The
  database is rebuilt.
* **1b, the climb's own table**: `gain_m`, `gradient_pct` and `category` move from `segment` to `climb`.
* **1c, the package**: `segments`, owning `segment`, `segment_gate_cell`, `segment_name_number` and `effort`, with what any
  segment has: matching a ride (`match.nim`: the gates, the efforts), a route (`routes.nim`), the number among those that
  share a name (`ordinal.nim`) and showing it by name (`display.nim`, `shown.nim`), renaming and retiring (`edit.nim`),
  overlap (`overlap.nim`), making and deleting (`make.nim`) and the ranks (`ranks.nim`, the queries of `attempts.nim`).
  `climbs` keeps finding climbs (`detect.nim`, `work.nim`, `climbs_done`: the work over the rides moves when hand-made
  segments need it, step 4), naming them from places (`naming.nim`), `climb`, finding one by its name as shown
  (`byname.nim`, whose messages say "climb"), the near-copies report (`duplicates.nim`: it reads a climb's gain and
  category), `nch climbs` (its params, sorting, report and lines), the climbs selection (`climb_selection`, pointing at
  `segment`), the subject, the frames, the summary section and `--climbs`.

Done 2026-12-03 (dev/HISTORY.md).
What `nch climbs` shows and does is unchanged.  Rebuild: the fragments are squashed (001 edited), the database made
again from the FIT files.

## After (each to be approved)

2. The ranks by period (all time, the last 12 months) and the rank at the time, in `segments` (dev/summary.md, E).
   Done 2026-12-03: `ranks.standings` (a ride's efforts, each with its places among its rider's efforts on the segment;
   the last 12 months back from now, so an older effort has no place there; at the time, among the efforts up to its
   start).  No "this year" (the author: too close to the last 12 months, and a new year is an odd boundary in the
   southern hemisphere).  Among everyone's is left until it is wanted.
3. The summary's section: the ride's efforts on any segment, with those ranks (the point `segments/kinds`).  Done
   2026-12-03: `segments/summarysection.nim` replaced the climbs section (kept in `climbs`, not contributed, as the author
   asked); a table for each kind, then the time, the last 12 months, all time and at the time; a place among the first
   three, among at least three efforts, carries its medal, gold, silver or bronze, a background (`places.nim`, the theme's
   styles).  A section's `read` is given the extensions, for a point of its own.
4. Segments made by hand; the long climbs found whole (TODO.md, "Long climbs found whole"); a selection of
   segments with `nch segments`.

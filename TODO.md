
# TODO

this is for tracking short-term related issues only.

longer term tasks go in dev/IDEAS.md or dev/BUGS.md.

## segments: frequent stretches, a kind of their own beside the climbs (dev/segments.md)

climbs stay exactly as they are; the frequent kind, `segment`, gets
its own command, selection and subject (`nch segments`, `nch map
segments`, `nch activities --segments`), sharing code, not a command,
with climbs: what it needs from climbs moves down into `sectors`.

1. [x] explore the detection (scratch script): frequent steps between
   route cells (coarsened to 200 m), the step straight back not a
   junction, a branch ignored under 30% of the main way, 10 rides,
   500 m: 367 segments, median 1.6 km, looked good on the map.
2. [x] matching moved into `sectors` (the task `efforts`,
   `efforts_done`, `addMatched`): climbs only find climbs.
3. [x] the detection in the program: a new activity package
   `segments`, its own table, contributing to `sectors/kinds`; found
   after an import (an upkeep task); only added, retired when they
   lapse; none that duplicates a climb (`overlap.nim`).
4. [ ] its command, selection and subject, built from what climbs has,
   moved down into `sectors` as far as both need it.

### decided for step 3

* a segment's route is cut from a real ride: the rides through the
  whole chain of cells, each cut from leaving the first cell to
  entering the last, the median length kept (gates out of the
  junctions); 500 m after the cut.
* a new chain is dropped when half of it or more lies along a stored
  sector (climb or segment).
* 200 m cells, a branch under 30% of the main way ignored, 10 rides
  (every user), 500 m; a task `segments` after `efforts` and `climbs`.
* segments are named by their roads (OpenStreetMap).  the main Overpass
  server turns away automated use (two tries: 504, then 502 at
  capacity); a Chile extract is 354 MB, for every new area.

### road names (decided)

* from OpenFreeMap vector tiles (OpenMapTiles, `transportation_name`,
  zoom 14; the address read from the TileJSON, as it changes with
  each build of the map), behind one module of a `roads` package so
  the source can be replaced; each tile filtered to its named road
  lines and kept in the cache (`data/roads`, our own text format),
  so a rebuild needs no network; fetched again after a long time.
* measured on the trial: 223 tiles, 13.6 MB downloaded in 21 s, 6.3
  MB of road lines kept (28 KB a tile).
* a segment's name: its principal road (most of the route within
  ~20 m), road classes only (no cable cars), a named cycleway
  counting; then the roads crossing the route at its two ends, where
  there are any ("Avenida X: A → B"); a subscript number tells apart
  the rest ("Camino a Farellones₇").  climbs keep their own naming.

### steps for 3

1. [x] the tile format reader (library `vectortile`; fuzzed).
2. [x] `roads` (reference): `source.nim` (OpenFreeMap), kept in
   `data/roads` (downloads may now be "not kept"), `road`,
   `ensureRoads`, `roadsAlong`, `roadCrossing`.
3. [x] `segments`: detection, the route cut from a ride, overlap,
   naming; the task `segments`.

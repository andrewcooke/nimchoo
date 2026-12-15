
# TODO

this is for tracking short-term related issues only.

longer term tasks go in dev/IDEAS.md or dev/BUGS.md.

## segments: frequent stretches as sectors, a kind of their own (dev/segments.md)

climbs stay exactly as they are; the frequent kind, `sector`, gets
its own command, selection and subject (`nch sectors`, `nch map
sectors`, `nch activities --sectors`), sharing code, not a command,
with climbs: what it needs from climbs moves down into `segments`.

1. [x] explore the detection (scratch script): frequent steps between
   route cells (coarsened to 200 m), the step straight back not a
   junction, a branch ignored under 30% of the main way, 10 rides,
   500 m: 367 segments, median 1.6 km, looked good on the map.
2. [x] matching moved into `segments` (the task `efforts`,
   `efforts_done`, `addMatched`): climbs only find climbs.
3. [ ] the detection in the program: a new activity package
   `sectors`, its own table, contributing to `segments/kinds`; found
   after an import (an upkeep task); only added, retired when they
   lapse; none that duplicates a climb (`overlap.nim`).
4. [ ] its command, selection and subject, built from what climbs has,
   moved down into `segments` as far as both need it.

### decided for step 3

* a sector's route is cut from a real ride: the rides through the
  whole chain of cells, each cut from leaving the first cell to
  entering the last, the median length kept (gates out of the
  junctions); 500 m after the cut.
* a new chain is dropped when half of it or more lies along a stored
  segment (climb or sector).
* 200 m cells, a branch under 30% of the main way ignored, 10 rides
  (every user), 500 m; a task `sectors` after `efforts` and `climbs`.
* sectors are named by their roads (OpenStreetMap).  the main Overpass
  server turns away automated use (two tries: 504, then 502 at
  capacity); a Chile extract is 354 MB, for every new area.

### open: where the road names come from

* leaning to OpenFreeMap vector tiles (OpenMapTiles schema, layer
  `transportation_name`), zoom 14, fetched where a sector needs a
  name: "no limits on requests", no key, bulk downloads capped at
  3,000 tiles / 50 MB, 4 at a time, own User-Agent; attribution.
  measured on central Paris (14/8297/5635): 422 KB compressed, 726 KB
  raw, 376 named road lines (297 names), the Champs-Élysées there.
  keep only the named road lines in a table, drop the tile; a reader
  for the tile format in Nim (protobuf + gzip).
* still to judge: how good the names are (name the trial chains, e.g.
  from tiles, before writing the reader).


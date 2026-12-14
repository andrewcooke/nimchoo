
# TODO

this is for tracking short-term related issues only.

longer term tasks go in dev/IDEAS.md or dev/BUGS.md.

## segments: frequent stretches as a second kind, one command (dev/segments.md)

1. [ ] explore the detection (scratch script): frequent steps between
   route cells, chained between junctions.  so far: 200 m cells, a
   branch ignored under 30% of the main way, 10 rides, 500 m: 367
   segments, median 1.6 km.  waiting on a look at the map.
2. [ ] one selection of segments (`segment_selection`, owned by
   `segments`) in place of `climb_selection`.
3. [ ] one command, `nch segments`, in place of `nch climbs`: the
   criteria of every segment in `segments`, a kind's own offered by its
   package; `--kinds`; the map's subject likewise.
4. [ ] frequent segments as a second kind (a new activity package, its
   own table, contributing to `segments/kinds`): only added, retired
   when they lapse; none that duplicates a climb (`overlap.nim`).

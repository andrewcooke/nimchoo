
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

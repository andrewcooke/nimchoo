# the map (done; a review next)

`nch map` is one page: the selected activities, two plots of their
values along the way, compared at any place clicked, and the climbs
and segments as filters.  It follows the selection.  What it does is in
`view/map/package.nim`, why in dev/HISTORY.md ("The map ...",
2026-12-29 and 30).

Next: `dev/REVIEW.md`, the review of what changed since 541f5a84, with
the reports in `dev/review/`.  First check the findings against the code
and put the decisions for the author at its top; then work through it.
The author sees that the map is slow with every ride selected: the times
and two proposed fixes are there (not yet agreed).

Offered, not decided: more values to plot (the impulse so far first;
heart rate zone, metres climbed so far, time ahead of one chosen ride);
values by time, so that the heart rate is seen to fall at a stop; making
the segments step of an import faster (68 s of 192 on the laptop, with
413 segments in place of 140).

Later: `--sort climb-heart-rate:CLIMB` (as `climb-time:CLIMB`); the heat
map, thought out again.

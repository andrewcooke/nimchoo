# the map (done; a review next)

`nch map` is one page: the selected activities, two plots of their
values along the way, compared at any place clicked, and the climbs
and segments as filters.  It follows the selection.  What it does is in
`view/map/package.nim`, why in dev/HISTORY.md ("The map ...",
2026-12-29 and 30).

Next: a critical review of what has changed since the last (from commit
541f5a84, 2026-12-26).  A question for it: about 1,000 lines of the page
are JavaScript, which `nimble test` does not run.

Agreed earlier and not done: `nch plot activity` goes, as the map has
its plots (`nch plot` keeps what is by day).

Offered, not decided: more values to plot (the impulse so far first;
heart rate zone, metres climbed so far, time ahead of one chosen ride);
values by time, so that the heart rate is seen to fall at a stop; making
the segments step of an import faster (68 s of 192 on the laptop, with
413 segments in place of 140).

Later: `--sort climb-heart-rate:CLIMB` (as `climb-time:CLIMB`); the heat
map, thought out again.

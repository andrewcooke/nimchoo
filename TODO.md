# the map (done; a review next)

`nch map` is one page: the selected activities, two plots of their
values along the way, compared at any place clicked, and the climbs
and segments as filters.  It follows the selection.  What it does is in
`view/map/package.nim`, why in dev/HISTORY.md ("The map ...",
2026-12-29 and 30).

Working through `dev/REVIEW.md`.  Done: `nch plot`
and `--file` gone; node tests of the page (README.md, "testing"); the
bugs of the page and its server; the map made fast.

The page's javascript is organised again (HISTORY, "All that is set on
the page of the map is in one object").

Next: the rest of `dev/REVIEW.md` (it says what is
left).  In the middle of what packages give the map: `git stash pop`,
then make it compile, `nimble test`, `nimble pages`, and compare
`nch map --worker --data NAME` with the program before.  `~/reboot.sh`
has not been run since the altitude, readings and positions changed.

Offered, not decided: more values to plot (the impulse so far first;
heart rate zone, metres climbed so far, time ahead of one chosen ride);
values by time, so that the heart rate is seen to fall at a stop; making
the segments step of an import faster (68 s of 192 on the laptop, with
413 segments in place of 140).

Later: `--sort climb-heart-rate:CLIMB` (as `climb-time:CLIMB`); the heat
map, thought out again.

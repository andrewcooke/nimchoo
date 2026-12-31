# the map (done; a review next)

`nch map` is one page: the selected activities, two plots of their
values along the way, compared at any place clicked, and the climbs
and segments as filters.  It follows the selection.  What it does is in
`view/map/package.nim`, why in dev/HISTORY.md ("The map ...",
2026-12-29 and 30).

Working through `dev/REVIEW.md` (stopped 2026-12-31).  Done: `nch plot`
and `--file` gone; node tests of the page (README.md, "testing"); the
bugs of the page's javascript.

Next, in order:

* the local branch `wip-review` (not pushed) has a commit each for: the
  server gets the absolute path of the database and `--theme`; a page
  asked for during an import waits for its end; a page notices that the
  database was made again.  They type-check together, but the tests have
  NOT been run on them as they are: run them on each, then put them on
  main.
* the same branch has the scripts that time the page in Firefox, in
  `dev/review/webtest-drafts/` (`measure.sh`, `measure.mjs`; they want
  leaflet.js and leaflet.css in `dl/`, and a copy of the database with
  every ride selected in `m/x.db`, beside them).
* two speed fixes.  With all 1,122 routes, on a quiet machine: zoom the
  map 0.64-0.81 s, move it 0.12, point at a ride in the list 0.67, zoom
  the plots 0.3-0.6, tick 0.35; loaded in 6.5 s (the times in the review
  were on a busy one).  The map: draw only the detail and the part that
  is in sight, and smooth only when zoomed in.  The plots: keep the
  picture of the lines, fade it, and draw the one picked on top.
* `/files/NAME` of the server, which no page asks for, goes.
* agreed for dev/BUGS.md: unticking with more than about 1,600 rides (the
  address is too long); a device that records less often than every 100m
  draws nothing; a turn back on a perfectly straight road vanishes.
* then `~/reboot.sh` (not run since these changes), and talk about how
  the javascript is organised before changing it.

Offered, not decided: more values to plot (the impulse so far first;
heart rate zone, metres climbed so far, time ahead of one chosen ride);
values by time, so that the heart rate is seen to fall at a stop; making
the segments step of an import faster (68 s of 192 on the laptop, with
413 segments in place of 140).

Later: `--sort climb-heart-rate:CLIMB` (as `climb-time:CLIMB`); the heat
map, thought out again.

# the page `nch ff` (in progress, 2027-01-01)

Agreed: a plot of the ticked impulses (a dot a ride, each in its
colour) against one measure of how hard the ride was (distance,
ascent ...); a list at the right as on the map, the impulses on top,
the measures under them (one at a time).  Each impulse is a share of
its own largest; its correlation is beside its name; the mouse on a
dot names the ride with its true figures.  The models' list is left
out until a measure of fitness is decided.

Done and pushed: `nch ff` is now `nch models`; what the pages share is
in `resource/web` (`parts.nim`, and its scripts).

Written, NOT committed (in the working tree): the package `view/ff`;
`activities/ffrides.nim` and `models/ffimpulses.nim`, which feed it;
`selectionMark` moved from the map to `subject/views`; `oneOf` and
`note` in `web/controls.js`; `axisOf` in `ui/quantity`; the browser
stand-in moved to `tests/support/browser.js`.  The last type-check and
build were not seen to finish, no test has run on it, and the page has
never been looked at.

Left to do:

* type-check, build, look at it in firefox on a copy of the real
  database, and time its data with every ride (heart rate and highest
  speed are worked out from the readings, so may be slow);
* tests: `tests/view/ff` (empty now), `ffrides`, `ffimpulses`,
  `axisOf`, `subject/views`, the scripts in node (`ff.test.js`, which
  `browser.js` already names); `ff` in `tests/support/webpages.nim`
  and in `tests/all.nim`; scenes in `nimble pages`;
* README, CLAUDE.md (`ff` among the singular commands), a HISTORY
  section for the page and for the name `nch models`;
* commit, push, `~/reboot.sh` (the installed `nch` is from before the
  rename);
* ask: BUGS.md and IDEAS.md still say `ff` for the models; and the
  `ff` entry of IDEAS.md could be cut down.

# the map (done, and reviewed)

`nch map` is one page: the selected activities, two plots of their
values along the way, compared at any place clicked, and the climbs
and segments as filters.  It follows the selection.  What it does is in
`view/map/package.nim`, why in dev/HISTORY.md ("The map ...",
2026-12-29 and 30).

Reviewed, and the review worked through (HISTORY, "The review after
the map").

The page's javascript is organised again (HISTORY, "All that is set on
the page of the map is in one object").

Next: nothing begun.  `dev/IDEAS.md` has a small one for the map (pace)
and a large one (fitness over time).

Offered, not decided: more values to plot (the impulse so far first;
heart rate zone, metres climbed so far, time ahead of one chosen ride);
values by time, so that the heart rate is seen to fall at a stop; making
the segments step of an import faster (68 s of 192 on the laptop, with
413 segments in place of 140).

Later: `--sort climb-heart-rate:CLIMB` (as `climb-time:CLIMB`); the heat
map, thought out again.

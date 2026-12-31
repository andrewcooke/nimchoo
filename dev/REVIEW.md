# The review after the map (2026-12-30)

Six independent reviewers read the program at 58d31b54, most of all what changed since 541f5a84 (2026-12-26).  Their
reports are in `dev/review/`, as they wrote them.  Nothing has been changed because of them yet, and most of what they
say has not been checked by a second reader: check a finding against the code before working on it.  This file and
`dev/review/` are deleted when all is worked through (what matters then goes to HISTORY).

* `1-nim.md`: duplicates and missing abstractions
* `2-slimming.md`: what no longer earns its place
* `3-javascript.md`: how the JavaScript is organised, with bugs
* `4-testing.md`: how to test the web pages
* `5-bugs.md`: bugs in the new parts
* `6-words.md`: whether the rules, docs and tests match the program

## Where to start

Not checked yet, but for what is marked so.

* (Fixed, 2026-12-31: the bugs of the page of the map, and of its server, that 3 and 5 found; what is left of them is in
  `BUGS.md`.)

Decided by the author and done, 2026-12-31: the two fixes for the slow map; tests of the JavaScript with node, and
`nimble pages` in Firefox (4); the state of the map's page in one place, and rules for the JavaScript in `CLAUDE.md` (6);
`nch plot`, `--file`, `map-style.json`, `gatecheck` and `gatetruth` are gone (2); the options that pass ids between a page
and the program say "internal use only" (6).

Done too, 2026-12-31: `2-slimming.md` (but for a test that the tools compile, and the credits, the fields and the CSS, which
went another way than it says), and of `6-words.md` the words (2, 6), the tests that find such (7: `core/test_comments`) and
the tests of what is gone (10).

Left:

* `1-nim.md`: 1, 7, 9, 10 and 4 are done, and of 3 the climbs and segments, of 8 its first step (the second, the
  matching, is not to be done: its speed matters).  Begun: 2 and 5 (what packages give the map: `MapValue`, `MapRides`
  and `MapPlaces` in place of `MapLine`; `web/view` makes every file of a view, `ViewFile`), in `git stash` ("WIP item
  7"), not compiling yet: `altitude/maplines.nim` and the tests are to be finished.  Left of 3: the shades of `ff`.
* `6-words.md`: `makeData` compares strings (5); the places on the map do not declare all the tables they read (8); the
  server taking the place of an older one has no test (9); lines of `README.md` and `CLAUDE.md` (11); `BUGS.md` (12).

## The map is slow with every ride selected

Done, 2026-12-31 (HISTORY, "The map gives Leaflet only what is seen", "The plots keep the picture of their lines").  The
times that were here were of a busy machine.  On a quiet one, with 1,122 routes: zoom the map 42 ms (it was 750), point at a
ride in the list 18 ms (670), move the map 35 ms; loaded in 6.7 s.  Left as they are: zooming the plots, 0.3 to 0.5 s, and
ticking a ride, 0.3 s, both of them the plots' lines worked out again.

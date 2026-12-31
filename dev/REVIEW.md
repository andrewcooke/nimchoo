# The review after the map (2026-12-30)

Six independent reviewers read the program at 58d31b54, most of all what changed since 541f5a84 (2026-12-26).  Their
reports are in `dev/review/`, as they wrote them.  Nothing has been changed because of them yet, and most of what they
say has not been checked by a second reader: check a finding against the code before working on it.  This file and
`dev/review/` are deleted when all is worked through (what matters then goes to HISTORY).

* `1-nim.md`: duplicates and missing abstractions
* `2-slimming.md`: what no longer earns its place
* `3-javascript.md`: how the JavaScript is organised, with bugs
* `4-testing.md`: how to test the web pages (with drafts that ran, in `webtest-drafts/`)
* `5-bugs.md`: bugs in the new parts
* `6-words.md`: whether the rules, docs and tests match the program

## Where to start

Not checked yet, but for what is marked so.

* (Fixed, 2026-12-31: the bugs of the page of the map, and of its server, that 3 and 5 found; what is left of them is in
  `BUGS.md`.)
* `Pick.start` is read by no page (2, 3, 4 and 6).
* **Checked**: `tools/gatecheck.nim` and `tools/gatetruth.nim` (931 lines) import a module that is gone, so they do not
  compile.

For the author to decide:

1. (Done: the two fixes for the slow map, 2026-12-31.)
2. (Agreed, and done: tests of the JavaScript with node inside `nimble test`, 2026-12-31.)  A tool that runs a few scenes
   in Firefox before a review (4).
3. Rules for the JavaScript in `CLAUDE.md` (6).  (Done: the state of the map's page is in one place, 2026-12-31.)
4. (Done: `nch plot` is gone, 2026-12-31, so the frames' machinery of `subject/views` is too.)
5. Delete the two broken tools, or mend `gatetruth` (2).
6. Whether `map-style.json` is used (2).  (`--file` was not, and is gone, 2026-12-31.)
7. "No ids anywhere": hide the options meant for programs from the help, or reword the rule (6).

## The map is slow with every ride selected

Done, 2026-12-31 (HISTORY, "The map gives Leaflet only what is seen", "The plots keep the picture of their lines").  The
times that were here were of a busy machine.  On a quiet one, with 1,122 routes: zoom the map 42 ms (it was 750), point at a
ride in the list 18 ms (670), move the map 35 ms; loaded in 6.7 s.  Left as they are: zooming the plots, 0.3 to 0.5 s, and
ticking a ride, 0.3 s, both of them the plots' lines worked out again.

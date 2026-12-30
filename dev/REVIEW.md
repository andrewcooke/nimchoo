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

* **Found by two, apart, so likely**: a reload can lose the zoom of the plots, and can leave the map on the whole world
  (3 and 5); the frames' machinery of `subject/views` serves only the plot, and should move there (1 and 2);
  `Pick.start` is read by no page (2, 3, 4 and 6).
* **Bugs reproduced by 5**: with very many rides, the time compared at a place is wrong; a page loaded during an import
  stays an error; a relative `--db` can open the map of another database; `--theme` is ignored by the map; a tab with an
  old cookie fills the log.
* **Checked**: `tools/gatecheck.nim` and `tools/gatetruth.nim` (931 lines) import a module that is gone, so they do not
  compile.

For the author to decide:

1. The two fixes for the slow map, below.
2. Tests of the JavaScript with node inside `nimble test` (0.75 s; node is then needed), and a tool that runs a few
   scenes in Firefox before a review (4).  Against writing it in Nim: 125 KB in place of 10, and up to 17 times slower.
3. Rules for the JavaScript in `CLAUDE.md` (6), and the state of the map's page in one place (3).
4. `nch plot` drawn by the same code as the map's plots, without d3 and Observable Plot: it would look a little
   different (3).
5. Delete the two broken tools, or mend `gatetruth` (2).
6. Whether these are used: `nch map --file`, `nch plot --file --frames`, `map-style.json` (2).
7. "No ids anywhere": hide the options meant for programs from the help, or reword the rule (6).

## The map is slow with every ride selected

Seen by the author, and measured in Firefox on a copy of the database: 1,122 routes, from the action to the picture.
The machine was busy with the reviewers (load 13 on 4 cores), so compare the times, do not take them as they are, and
measure again on a quiet one.

| action | time |
|---|---|
| zoom the map | 2.8 to 3.1 s (0.8 s with no smoothing) |
| drag the map | 0.3 to 0.5 s (0.16 s with no smoothing) |
| tick a ride, or apply a filter | 2.3 s |
| point at a ride in the list | 1.9 to 2.2 s, of which the map 0.05 s |
| zoom the plots | 1.1 s |
| click a route | 0.3 s |
| mouse over a plot | 0.09 s |

To load: heart rates 19 s, routes 11 s (16 MB), elapsed time, climbs and segments 5 s each.

("Ticking takes 43 ms", in HISTORY, was wrong: it left out the drawing.)

* **The map**: the routes have 608,000 corners, and `smoothPath` makes 2.4 million points of them, which Leaflet works
  out again at each zoom.  Proposed: draw at each zoom only the detail that shows, and smooth only when zoomed in.
* **Pointing at a ride**: the plots draw every line again to pick out one.  Proposed: keep the picture, fade it, and draw
  the one line on top.
* **Ticking, and zooming the plots**: every line is worked out again.  Measure after the other two.
* **Loading**: measure on a quiet machine first.

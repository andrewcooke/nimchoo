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

(one that is not there had not finished when this was saved: ask it again)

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

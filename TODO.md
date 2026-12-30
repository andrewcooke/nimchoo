# one page: the map with plots, compared at a place

`nch map` becomes this page; `nch plot activity` goes (`nch plot` keeps
what is by day).  Rides are compared at a place, not at a time, and
coloured by the order of the selection (`nch activities --sort KEY
--select`), so that a trend shows as a run of colours.

* map: the activities, climbs and segments that are selected.  The
  street map is only background, and the routes are one colour.
* the map is the whole page; the lists and the plots are panels over it
  that fold.
* list, at the top right: the activities in the selection's order, by date, each with
  its colour and its box.  The mouse over one gives its whole name and
  picks out its curves, or draws it if it is not ticked; nothing else
  picks one out.
* plots, two, under the map: any value (y) by distance (x), zoomed
  along x.  A line is a pass, not a ride (one ride may pass twice, in
  one colour).  Aligned at the start of each ride until a click.
* a click on the map aligns the plots there, for the rides that pass
  within about 50m, in the most popular direction (the first ride's if
  equal), marked by a triangle.
* `r` reverses the direction, if any ride went the other way; `x`
  changes between distance and time, stops included.
* sectors (agreed): a click says
  where, on any road, the middle of a climb too; if it is on a
  selected climb or segment the extent is marked on the plots.
  Shift-click is the same place, but only the attempts on the sector
  there, in its direction; again, the next sector if several overlap.
  A click near a sector's start or finish snaps to it.  An activity is
  picked out in the list, not on the map.  The climbs and segments have
  lists too, with boxes, under the activities': they are filters, used
  or not (`apply`), and what is ticked is dark on faint routes (done;
  there are no frames, and no heat map until it is thought out again).
* the colours are a new style of the theme, a range, chosen for the
  pages (which are light, and read no theme today): `rank`, 0 the
  first of the selection, read in the worker with `theme.lookOf`.
  Routes ask the page for their ride's colour by subject and id, as
  the climbs' map draws rides too, whose ids are not its things'.

* the page follows the selection (agreed).  Reloading gives the new selection and
  keeps what was set on the page wherever it still means something,
  else its default, saying so.  Rides are remembered by id, never
  shown; that a rebuild changes those does not matter (the author).
  Then following by itself is only the page noticing a change
  and doing the same: the last step.

Steps, each of use without the next.  All are done but the last (before
the climbs and segments, 4, the author liked the page as it was: commit
37d9104d, to go back to if they make it too complicated):

6. the page notices a new selection by itself: it asks the server about
   once a second, only while its tab is visible, and only the selection
   counts (an import must not keep redrawing it).

What a reload keeps, built into each step as it is made:

* always: the filters, values plotted, distance or time, zoom.
* where the map is, unless none of the new rides is in sight.
* the clicked point and direction, if a new ride passes there; else the
  plots are aligned at the start.
* only the attempts on a sector, if it is still selected; else a plain
  click.
* unticked rides stay so, new ones start ticked; all, if none would be.

Next is 6 (state of 2026-12-30; not yet given the go-ahead).  To judge with a mixed
selection: activities in the list are cut in the middle, which says
little when all end at the same place (cut them at the end, or leave
out the finish time and the sport?).

The maps of the climbs and of the segments (`nch map climbs`) will
probably go (the author, not decided yet), and with them the bands
(`map-sectors.js`), `map+climb`, `map+segment`, `--frames` and the frames
as an idea: nothing is to be done to them until then.

Offered, not decided: more values to plot (the
impulse so far first; heart rate zone, metres climbed so far, time
ahead of one chosen ride); values by time, so that the heart rate is
seen to fall at a stop; making the segments step of an import faster
(68 s of 192 on the laptop, with 413 segments in place of 140).

Later: `--sort climb-heart-rate:CLIMB` (as `climb-time:CLIMB`).

# one page: the map with plots, compared at a place

`nch map` becomes this page; `nch plot activity` goes (`nch plot` keeps
what is by day).  Rides are compared at a place, not at a time, and
coloured by the order of the selection (`nch activities --sort KEY
--select`), so that a trend shows as a run of colours.

* map: the activities, climbs and segments that are selected.  The
  street map is only background: less colour, less contrast.  Whether
  the routes are coloured too is to be tried.
* list, a column at the right (so the map is squarer): the activities
  in the selection's order, each with its colour and its box.  The
  mouse over one picks out its curves.
* plots, two, under the map: any value (y) by distance (x), zoomed
  along x.  A line is a pass, not a ride (one ride may pass twice, in
  one colour).  Aligned at the start of each ride until a click.
* a click on the map aligns the plots there, for the rides that pass
  within about 50m, in the most popular direction (the first ride's if
  equal), marked by a triangle.
* `r` reverses the direction, if any ride went the other way; `x`
  changes between distance and time.
* sectors (agreed): a click says
  where, on any road, the middle of a climb too; if it is on a
  selected climb or segment the extent is marked on the plots.
  Shift-click is the same place, but only the attempts on the sector
  there, in its direction; again, the next sector if several overlap.
  A click near a sector's start or finish snaps to it.  An activity is
  picked out in the list, not on the map.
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

Steps, each of use without the next (the author said go for the
first; no code written yet):

1. the background quieter (a css filter on the tiles, almost grey); the list as a column, coloured, picking out
   a ride; routes coloured, to see.
2. the plots, aligned at the start.
3. a click on a road, the triangle, `r`.  First time finding the
   passes on a copy of the database.
4. sectors.
5. `x`.
6. the page notices a new selection by itself: it asks the server about
   once a second, only while its tab is visible, and only the selection
   counts (an import must not keep redrawing it).

What a reload keeps, built into each step as it is made:

* always: frames, values plotted, distance or time, zoom.
* where the map is, unless none of the new rides is in sight.
* the clicked point and direction, if a new ride passes there; else the
  plots are aligned at the start.
* only the attempts on a sector, if it is still selected; else a plain
  click.
* unticked rides stay so, new ones start ticked; all, if none would be.

Later: `--sort climb-heart-rate:CLIMB` (as `climb-time:CLIMB`).

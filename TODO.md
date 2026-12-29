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
* sectors: the extent is marked on the plots; how one is chosen, and
  whether only attempts are then shown, is open (shift-click?).
* the colours are a new style of the theme, a range, chosen for the
  pages (which are light, and read no theme today).

Steps, each of use without the next:

1. the background quieter; the list as a column, coloured, picking out
   a ride; routes coloured, to see.
2. the plots, aligned at the start.
3. a click on a road, the triangle, `r`.  First time finding the
   passes on a copy of the database.
4. sectors.
5. `x`.

Later: `--sort climb-heart-rate:CLIMB` (as `climb-time:CLIMB`).

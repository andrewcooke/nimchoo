## Small maps: a ride, a climb or a segment drawn in braille over its page, with the places round it.
##
## Code the activity packages share, so that every small map is drawn alike and by the same key, `m`: a package that
## manages a subject says what its map is of and offers it to the summary (`offered.mapInset`, to `summary/insets`).
## `activities`: the route of the ride; `sectors`: a climb or a segment, on a map three times its size.
##
## **The map** (`drawing.nim`) is north up, a dot as many metres each way, in as many characters as the window gives it.
## It has the route in the theme's `em`; the names of up to seven places (`place`), the most populous, never over the
## route; and behind them the roads that the user has ridden, in `ctxt`, only just there.  **With the cursor on a row
## that is about a part of a ride**, the part is in `em` and the ride in `hide`: on the map of a ride its own part (an
## effort, a best time); on that of a sector the sector, and the ride of the effort.  **The roads are every ride's**,
## not only those over the climb, as those of some rides look like a road that ends for no reason; but where they would
## take more than 30% of the map (a city), only the most ridden, as many as take no more.  How full the map is decides,
## not how many rides there are.  **On a page that lists rides** (the efforts on a climb, the rides with a tag) the
## roads are those of the rides it shows (`laidout.Behind`): with the list folded (`+`) there are none, with `-` they
## are the selected rides', and with `=` every ride's, listed or not, as above.  The page of a ride lists none, and has
## every ride's.
##
## **It can be wider** (`Z`, `z`: `ui/browsing`), a step of √2 at a time round the same middle, and never closer than
## its own size, so that what it is of is always in sight.
##
## **The discs** are where the route starts (`start`, green) and finishes (`finish`, red), or the part of a ride that
## the cursor's row is about; the green alone, if they are in one place.  Of a heart-rate zone, which is in many parts,
## they are the ride's, and what was mostly in it is in its colour (`about.mostIn`).
##
## The places are GeoNames' (`names`: those loaded to name the rides), and nothing is downloaded (`reading.nim`).

import ../../../core/manifest

const package* =
  Package(depends: @["db", "geo", "importer", "names", "summary", "ui", "user"])

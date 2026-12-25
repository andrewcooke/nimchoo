## Small maps: a ride, a climb or a segment drawn in braille over its page, with the places round it.
##
## Code the activity packages share, so that every small map is drawn alike and by the same key, `m`: a package that
## manages a subject says what its map is of and offers it to the summary (`offered.mapInset`, to `summary/insets`).
## `activities`: the route of the ride; `sectors`: a climb or a segment, on a map three times its size.
##
## **The map** (`drawing.nim`) is north up, a dot as many metres each way, in as many characters as the window gives it.  It
## has the route in the theme's `em`; the names of up to seven places (`place`), the most populous, never over the route; and
## behind them, for what is too small to know by its shape, the roads that the user has ridden, in `hide`.  **Those are every
## ride's**, not only those over the climb, as those of some rides look like a road that ends for no reason; but where they
## would take more than 30% of the map (a city), only the most ridden, as many as take no more.  How full the map is
## decides, not how many rides there are.
##
## **The discs** are where a climb or a segment starts (`start`, green) and finishes (`finish`, red), also on the map of a
## ride for the part that the cursor's row is about, and where the user often starts from (`home`, blue: home, a partner's, a
## parent's): ten rides or more that start within 250m of each other.  A
## home is shown only where the route comes within 250m of it, on the route.
##
## The places are GeoNames' (`names`: those loaded to name the rides), and nothing is downloaded (`reading.nim`).

import ../../../core/manifest

const package* =
  Package(depends: @["db", "geo", "importer", "names", "summary", "ui", "user"])

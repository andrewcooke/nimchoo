## The gates of a sector, the lines across the road that a ride has to cross at its start and at its finish, as the map
## draws them: read from its route, and as a property of the features of the kinds (`climbs`, `segments`).

import std/[json, options]
import ../../../core/errors
import ../../resource/db/store
import ../../view/map/lines
import ./[match, routes]

{.push raises: [].}

proc gatesOf*(st: Store, sector: int64): seq[GateLine] {.raises: [StoreError].} =
  ## The start and the finish of the sector (the lines `overPaths` counts a pass across); none if it has no length.
  let g = gateLines(readRoute(st, sector))
  if g.isSome:
    result = @[g.get.start, g.get.finish]

func gatesProperty*(gates: openArray[GateLine]): string =
  ## The property `gates` of a feature: the two lines, each two points `[lon, lat]`.
  ",\"gates\":" & $gatesJson(gates)

## The last resort of a segment's naming (climbs and sectors), when their own rules find nothing: the park or reserve
## its middle lies in ("Santuario de la Naturaleza Los Nogales"), else the nearest pass, peak or hill within 5 km ("near
## Cuesta de Lo Prado": GeoNames, `names/climb.nearestTerrain`), else the nearest park within `parkM` ("near Monumento
## Natural Quebrada de La Plata": the map's parks, `roads.nearestPark`, private reserves among them), else the nearest
## town within 50 km ("near Curacaví": GeoNames, `names/climb.nearestTown`), else its position ("-24.5000,-69.2500":
## `geo/position`, as `--near` and `--at` take it, and a map finds it).  Generic, but always a name.

import std/options
import ../../../core/errors
import ../../library/geo/[box, position]
import ../../resource/db/store
import ../../reference/names/[climb, countries]
import ../../reference/roads/roads
import ./match

{.push raises: [].}

const parkM = 10_000.0 ## a park this near the middle of a segment is what it is near

func middleOf(p: Path): LonLat =
  (p.lon[p.len div 2], p.lat[p.len div 2])

proc lastResortName*(
    st: Store, r: Roads, n: Names, route: Path
): string {.raises: [StoreError, DownloadError].} =
  ## The segment's name by what it is in or near, or where it is (a DownloadError if the parks or the names are needed
  ## and cannot be had, an OfflineError with `--no-network`: the segment is left to be named later).  The route has a
  ## point.
  doAssert route.len > 0, "a segment's route has points"
  let at = middleOf(route)
  r.ensureParks(widened([at.lon], [at.lat], parkM))
  let park = st.nearestPark(at, parkM)
  if park.isSome and park.get.metres == 0:
    return park.get.name
  let terrain = n.nearestTerrain(at.lon, at.lat)
  if terrain.isSome:
    return "near " & terrain.get.name
  if park.isSome:
    return "near " & park.get.name
  let town = n.nearestTown(at.lon, at.lat)
  if town.isSome:
    return "near " & town.get.name
  positionText(at)

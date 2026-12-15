## Naming a climb: from its route (positions in order, the last being the top) it finds
## the country of the top, makes sure the names of that country are in the table (names/lookup.nim), looks at the features
## near the route and picks a name by the rules of climbpick.nim; a landmark (`landmarks.nim`) holding the top comes first.  A name, or none; or a DownloadError if the names
## were needed and could not be had.  `nearestTerrain` and `nearestTown` are last resorts of a segment's naming (climbs
## and sectors), when nothing nearer names it.

import std/options
import ../../../core/errors
import ../../library/geo/geo
import ./[climbpick, codes, countries, landmarks, lookup]

{.push raises: [].}

func middleOf(route: openArray[XY]): XY =
  ## The point half way along the route.
  let half = route.length / 2.0
  var travelled = 0.0
  for i in 0 ..< route.high:
    let step = dist(route[i], route[i + 1])
    if step > 0 and travelled + step >= half:
      let u = (half - travelled) / step
      return XY(
        x: route[i].x + u * (route[i + 1].x - route[i].x),
        y: route[i].y + u * (route[i + 1].y - route[i].y),
      )
    travelled += step
  route[^1]

proc candidatesNear(
    n: Names, lons, lats: openArray[float]
): seq[Candidate] {.raises: [StoreError].} =
  ## The features near the climb, with their distances from its top and from its middle.
  if lons.len == 0:
    return
  let pr = projection(lons[0], lats[0])
  var route: seq[XY]
  for i in 0 ..< lons.len:
    route.add pr.project(lons[i], lats[i])
  let top = route[^1]
  let middle = middleOf(route)
  for f in n.featuresNear(lons, lats):
    let p = pr.project(f.lon, f.lat)
    result.add Candidate(
      name: f.name,
      code: f.code,
      isPlace: f.isPlace,
      fromTopM: dist(p, top),
      fromMiddleM: dist(p, middle),
    )

proc nameClimb*(
    n: Names, lons, lats: openArray[float]
): Option[Pick] {.raises: [StoreError, DownloadError].} =
  ## The name for a climb: none if there is nothing near to name it by.  A DownloadError if the names are needed
  ## and cannot be had (an OfflineError with `--no-network`: the climb is left to be named later).
  if lons.len == 0:
    return none(Pick)
  # a landmark of the author's own comes before everything (even offline: it is not a download)
  let own = landmarkAt(n.st, lons[^1], lats[^1])
  if own.isSome:
    return some(
      Pick(
        name: own.get.landmark.name,
        kind: pkLandmark,
        tier: 0,
        distanceM: own.get.distanceM,
      )
    )
  if n.prepare(lons, lats).status != rdReady:
    return none(Pick)
  pickClimbName(n.candidatesNear(lons, lats))

const
  terrainSearchM = 5_000.0
    ## how far a pass, peak or hill is looked for, by `nearestTerrain`
  townSearchM = 50_000.0 ## how far a town is looked for, by `nearestTown`

proc nearestOf(
    n: Names,
    lon, lat, withinM: float,
    wanted: proc(f: Found): bool {.noSideEffect, raises: [].},
): Option[tuple[name: string, metres: float]] {.raises: [StoreError, DownloadError].} =
  ## The wanted feature nearest the point, within `withinM`, and how far it is.
  if n.prepare([lon], [lat], withinM).status != rdReady:
    return none(tuple[name: string, metres: float])
  for f in n.featuresNear([lon], [lat], withinM):
    if not wanted(f):
      continue
    let d = haversine(lon, lat, f.lon, f.lat)
    if d <= withinM and (result.isNone or d < result.get.metres):
      result = some((f.name, d))

proc nearestTerrain*(
    n: Names, lon, lat: float
): Option[tuple[name: string, metres: float]] {.raises: [StoreError, DownloadError].} =
  ## The pass, peak or hill within `terrainSearchM` of the point, by the order of kinds of the climbs' rules
  ## (`climbpick.pickTerrain`), and how far it is: a last resort of a segment's naming, as `nearestTown`.
  if n.prepare([lon], [lat], terrainSearchM).status != rdReady:
    return none(tuple[name: string, metres: float])
  let found = pickTerrain(n.candidatesNear([lon], [lat]), terrainSearchM)
  if found.isSome:
    return some((found.get.name, found.get.fromMiddleM))

proc nearestTown*(
    n: Names, lon, lat: float
): Option[tuple[name: string, metres: float]] {.raises: [StoreError, DownloadError].} =
  ## The populated place nearest the point (not an abandoned one), within `townSearchM`, and how far it is: the last
  ## thing a segment is named by, when there is nothing nearer to name it by.  None if there is none so near.  A
  ## DownloadError as `nameClimb`.
  n.nearestOf(
    lon,
    lat,
    townSearchM,
    func (f: Found): bool =
      f.isPlace and not f.code.isInactivePlace,
  )

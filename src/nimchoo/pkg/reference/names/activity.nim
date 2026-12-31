## Naming an activity, from the route alone:
##
##   shape (shape.nim)        name
##   out and back             "<destination> and back"      the destination is where the ride turns round
##   one way                  "to <destination>"            ... where it ends (the furthest point)
##   loop                     "loop via <feature>"          a feature along the route, well away from the start
##   mixed                    "around <feature>"            (the same)
##   local                    "at <start place>"            (just the start place if that is "near ...")
##
## and a START place of its own, for finding rides from somewhere: the nearest populated place within 5 km, "near ..."
## out to 20 km, none beyond.  Both are text, "" when there is nothing to say.
##
## Destination and feature are found the same way: a landmark of the author's own (`landmarks.nim`) comes first; else,
## for a destination, the road it turned round on if that is named after a pass (`passroad.nim`); then a pass, a peak or
## a hill within 700 m of the turning point (only there: one that is merely passed says little of a ride, and one
## further off nothing); then anything else as near; else within half the distance out (at least 1.5 km).  Among the
## features found the kinds go in a fixed order (town, section of a town, park or reserve, lake, range / valley / ...,
## farm or bridge) and the first kind that has anything wins; within a kind the closest.  A feature along a route is one
## within 2 km of it and at least a third of the way out from the start.

import std/[algorithm, math, options, sequtils, strutils]
import ../../../core/errors
import ../../library/geo/[box, geo, position]
import ../../library/profiling/profiling
import ../roads/roads
import ./[climbpick, codes, countries, landmarks, lookup, passroad, shape]

{.push raises: [].}

const
  closeM = 700.0 ## a destination this close to the turning point wins whatever its kind
  turnedOnM = 60.0 ## a ride turned round on a road this near its turning point
  minReachM = 1500.0
    ## the least distance a destination is looked for round the turning point
  viaRouteM = 2000.0 ## a feature along the route is within this of it
  viaGridM = 2500.0 ## the size of the cells that route is cut into to find them
  startNearM = 5000.0 ## the start place is this near, or "near ..." up to startFarM
  startFarM = 20_000.0
  zoneVotes = 15 ## how many of the places nearest the start decide its time zone

type ActivityNames* = object
  start*: string ## "" if none
  name*: string ## "" if none
  shape*: ShapeKind
  gpsErrors*: int
    ## searches for a place not made because the positions were too far apart (bad GPS fixes): the start, the turning
    ## point, and each stretch along the route
  zone*: Option[string]
    ## the time zone of the places near the start (none if none has one: `zoneOf`)

type DestKind* = enum
  ## How a feature ranks as a destination, the first the best.
  dkTown
  dkSection ## of a town
  dkPark ## or a reserve
  dkLake
  dkArea ## a range, a valley or another area
  dkFarm ## or a bridge

func destKind*(f: Found): Option[DestKind] =
  ## How a feature ranks as a destination; none: not wanted (abandoned places, and everything that is not of a kind).
  if f.isPlace:
    if f.code.isInactivePlace:
      none(DestKind)
    elif f.code == neighbourhoodCode:
      some(dkSection)
    else:
      some(dkTown)
  elif f.code in parkCodes:
    some(dkPark)
  elif f.code in lakeCodes:
    some(dkLake)
  elif f.code in areaCodes:
    some(dkArea)
  elif f.code in farmCodes:
    some(dkFarm)
  else:
    none(DestKind)

func choose*(found: openArray[(Found, float)]): Option[Found] =
  ## The first kind that has anything wins; the closest within it.  (Pairs of a feature and its distance.)
  var best = DestKind.high
  var bestD = 0.0
  for (f, d) in found:
    let k = destKind(f)
    if k.isNone:
      continue
    if result.isNone or k.get < best or (k.get == best and d < bestD):
      result = some(f)
      best = k.get
      bestD = d

func startText*(found: openArray[(Found, float)]): string =
  ## The start place from the features near the start (with their distances): the nearest populated place, plain within
  ## 5 km, "near ..." within 20 km, else "".
  var bestD = startFarM + 1.0
  var name = ""
  for (f, d) in found:
    if f.isPlace and not f.code.isInactivePlace and d < bestD:
      bestD = d
      name = f.name
  if name.len == 0 or bestD > startFarM:
    ""
  elif bestD <= startNearM:
    name
  else:
    "near " & name

func zoneOf*(found: openArray[(Found, float)]): Option[string] =
  ## The time zone of the places near a position: the one most of the nearest `zoneVotes` that have one give (the
  ## nearest's, of two as common), so that a place across a border, or one GeoNames gives the wrong zone, is outvoted.
  var near = @found
  near.sort(
    proc(a, b: (Found, float)): int =
      cmp(a[1], b[1])
  )
  var votes: seq[(string, int)]
  for (f, _) in near:
    if f.zone.isNone:
      continue
    var k = 0
    while k < votes.len and votes[k][0] != f.zone.get:
      inc k
    if k == votes.len:
      votes.add (f.zone.get, 0)
    inc votes[k][1]
    var given = 0
    for v in votes:
      given += v[1]
    if given == zoneVotes:
      break
  var best = 0
  for k, v in votes:
    if v[1] > votes[best][1]:
      best = k
  if votes.len > 0:
    some(votes[best][0])
  else:
    none(string)

func nameFor*(shape: ShapeKind, start, destination, via: string): string =
  ## The name in the form of the shape; "" when what it needs is missing.
  case shape
  of skLocal:
    if start.len == 0:
      ""
    elif start.startsWith("near "):
      start
    else:
      "at " & start
  of skOutAndBack:
    (if destination.len > 0: destination & " and back" else: "")
  of skOneWay:
    (if destination.len > 0: "to " & destination else: "")
  of skLoop:
    (if via.len > 0: "loop via " & via else: "")
  of skMixed:
    (if via.len > 0: "around " & via else: "")

proc around(
    n: Names, lon, lat, radiusM: float, gpsErrors: var int
): seq[(Found, float)] {.raises: [StoreError, DownloadError].} =
  ## The features within the radius of a position, with their distances (the names are made available first).  A search
  ## too wide to make (the radius is set by the distance to a position that is a bad fix) is counted in `gpsErrors`.
  case n.prepare([lon], [lat], radiusM).status
  of rdTooWide:
    inc gpsErrors
    return
  of rdNothing:
    return
  of rdReady:
    discard
  for f in n.featuresNear([lon], [lat], radiusM):
    let d = haversine(lon, lat, f.lon, f.lat)
    if d <= radiusM:
      result.add (f, d)

func pointOfReturn*(parts: openArray[Part]): Option[Position] =
  ## Where a ride with this route turned round: the point furthest from its start (`shape`), whatever its shape; none
  ## for one that never got far from its start (local), or has no positions.
  var lons, lats: seq[float]
  for part in parts:
    lons.add part.lons
    lats.add part.lats
  let sh = shapeOf(lons, lats)
  if sh.kind == skLocal:
    return
  some(projection(lons[0], lats[0]).unproject(sh.points[sh.turn]))

func terrainOf(found: openArray[(Found, float)]): Option[string] =
  ## The pass, else the peak, else the hill among the features (with their distances), by the climbs' rule.
  var candidates: seq[Candidate]
  for (f, d) in found:
    candidates.add Candidate(
      name: f.name, code: f.code, isPlace: f.isPlace, fromTopM: d, fromMiddleM: d
    )
  pickTerrain(candidates, closeM).map(
    func (c: Candidate): string =
      c.name
  )

proc passRoadAt(
    n: Names, r: Roads, at: Position
): Option[string] {.raises: [StoreError, DownloadError].} =
  ## The road at the position that is named after a pass, if one is.
  r.ensureRoads(widened([at.lon], [at.lat], turnedOnM))
  for name in n.st.roadsNear(at, turnedOnM):
    if name.isPassRoad:
      return some(name)

proc destinationOf(
    n: Names, r: Roads, turn: Position, farM: float, gpsErrors: var int
): string {.raises: [StoreError, DownloadError].} =
  ## What a ride that turned round (or ended) there, `farM` from its start, went to; "" if there is nothing to say.
  let own = landmarkAt(n.st, turn.lon, turn.lat)
  if own.isSome:
    return own.get.landmark.name
  let road = n.passRoadAt(r, turn)
  if road.isSome:
    return road.get
  let found = n.around(turn.lon, turn.lat, max(farM / 2.0, minReachM), gpsErrors)
  let close = found.filterIt(it[1] <= closeM)
  let terrain = close.terrainOf
  if terrain.isSome:
    return terrain.get
  for among in [close, found]:
    let pick = choose(among)
    if pick.isSome:
      return pick.get.name

proc nameActivity*(
    n: Names, r: Roads, parts: openArray[Part]
): ActivityNames {.raises: [StoreError, DownloadError].} =
  ## The start place and the name of an activity with this route (its stretches of riding, in order).  The names
  ## along the route are looked for one stretch at a time, so that a stretch with a bad fix is left out (and counted)
  ## and the others are still used.
  var lons, lats: seq[float]
  for part in parts:
    lons.add part.lons
    lats.add part.lats
  if lons.len == 0:
    return
  timed "naming: start place":
    let found = n.around(lons[0], lats[0], startFarM, result.gpsErrors)
    result.start = startText(found)
    result.zone = zoneOf(found)
  var sh: Shape
  timed "naming: shape":
    sh = shapeOf(lons, lats)
  result.shape = sh.kind
  if sh.kind == skLocal:
    result.name = nameFor(sh.kind, result.start, "", "")
    return
  let pr = projection(lons[0], lats[0])
  let origin = XY(x: 0.0, y: 0.0)
  case sh.kind
  of skOutAndBack, skOneWay:
    let turn = pr.unproject(sh.points[sh.turn])
    var destination: string
    timed "naming: destination":
      destination = n.destinationOf(r, (turn.lon, turn.lat), sh.farM, result.gpsErrors)
    result.name = nameFor(sh.kind, result.start, destination, "")
  of skLoop, skMixed:
    # a landmark along the route, well away from the start, else a feature there.  (The features are measured to the
    # route in Nim, with a grid: the same in SQL, `ST_Distance` of each feature in the route's box to the line, named
    # the same places for 553 of 560 rides but took 16 to 60 s against a few seconds for all of naming.  Do not move it
    # without measuring again.)
    var via = ""
    var bestD = viaRouteM + 1.0
    timed "naming: via (landmarks)":
      for l in n.st.listLandmarks():
        let xy = pr.project(l.lon, l.lat)
        let d = pointLineDistance(xy, sh.points)
        if dist(xy, origin) >= sh.farM / 3.0 and d <= l.radiusM and d < bestD:
          via = l.name
          bestD = d
    if via.len == 0:
      var cands: seq[(Found, float)]
      var grid: RouteGrid
      timed "naming: via (route grid)":
        grid = newRouteGrid(sh.points, viaGridM)
        # (so that a feature is measured only to the route near it)
      for part in parts:
        var status: Readiness
        timed "naming: via (prepare)":
          status = n.prepare(part.lons, part.lats, viaRouteM).status
        case status
        of rdTooWide:
          inc result.gpsErrors
        of rdNothing:
          discard
        of rdReady:
          timed "naming: via (features near, measure)":
            for f in n.featuresNear(part.lons, part.lats, viaRouteM):
              let xy = pr.project(f.lon, f.lat)
              if dist(xy, origin) < sh.farM / 3.0:
                continue
              let d = grid.distanceWithin(xy, viaRouteM)
              if d.isSome:
                cands.add (f, d.get)
      let pick = choose(cands)
      if pick.isSome:
        via = pick.get.name
    result.name = nameFor(sh.kind, result.start, "", via)
  of skLocal:
    discard

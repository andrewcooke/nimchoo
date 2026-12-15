## Naming the sectors by their ways (`roads`): the cycle route along half or more of the route (within `alongM` of it;
## the most local, if several: "Mapocho 42k", whose ways often have no name), else the road along most of it, then the
## roads that cross the ride at the sector's two ends, looked for along its leads (the ride through the end cells, where
## the junctions are: the route stops short of them) near the route's ends, the most important there (by the class of
## road; not one that lies along the sector, as its own cycleway): "Avenida Holanda: Luis Thayer Ojeda → Avenida Los
## Leones", "Camino al Volcán: from Camino al Toyo", or "Camino a Farellones" with no road crossing at either end (its
## number tells it from the others of that name: `segments/ordinal.nim`).  No route nor road along it: the park it is
## in or near, or the town it is near (`segments/lastresort`); "" (looked at, and nothing to call it) only far from
## any.  The roads and routes are fetched when they are not kept (`roads.ensureRoads`,
## `ensureRoutes`); with `--no-network` the sector waits, unnamed (null), for a run that may use the network, as does
## one whose route cannot be read (damaged data).
import std/[options, sequtils, strformat]
import ../../../core/errors
import ../../library/geo/box
import ../../resource/db/[statement, store]
import ../../reference/names/countries
import ../../reference/roads/roads
import ../segments/[edit, lastresort, match, routes]

{.push raises: [].}

const
  alongM = 20.0 ## a road this near the route lies along it
  routeShare = 0.5 ## a cycle route along this share of the route, or more, names it
  crossingM = 300.0
    ## a road crossing a lead this near the route's end is the junction there (a lead is at most a cell, 200 m, across)
  marginM = 100.0 ## round the route and its leads, for the roads to have

type Named* = object
  named*, nothing*: int ## sectors given a name, and those with no road along them
  left*: int
    ## sectors left without a name (null): `--no-network`, and the roads round them not kept
  damaged*: seq[int64]
    ## sectors whose route cannot be read: left unnamed, to be tried again

func points(p: Path): seq[LonLat] =
  for i in 0 ..< p.len:
    result.add (p.lon[i], p.lat[i])

func nameOf*(road: string, start, finish: Option[string]): string =
  ## "Road: A → B", "Road: from A", "Road: to B", or "Road".
  if start.isSome and finish.isSome:
    fmt"{road}: {start.get} → {finish.get}"
  elif start.isSome:
    fmt"{road}: from {start.get}"
  elif finish.isSome:
    fmt"{road}: to {finish.get}"
  else:
    road

proc leadOf(
    st: Store, id: int64, column: string
): seq[LonLat] {.raises: [StoreError].} =
  let lead = parseLineString(
    st.db.scalar(
      Option[string],
      "select AsText(" & column & ") from sector where segment_id = :id",
      id = id,
    )
  )
  if lead.isSome:
    result = lead.get.points

proc nameOne(
    r: Roads, st: Store, id: int64, route: Path
): string {.raises: [StoreError, DownloadError].} =
  ## The sector's name from its roads ("" if none lies along it).
  let line = route.points
  let leadIn = st.leadOf(id, "lead_in")
  let leadOut = st.leadOf(id, "lead_out")
  var lons, lats: seq[float]
  for p in line & leadIn & leadOut:
    lons.add p.lon
    lats.add p.lat
  let box = widened(lons, lats, marginM)
  r.ensureRoads(box)
  r.ensureRoutes(box)
  let routes = st.routesAlong(line, alongM, routeShare)
  let along = st.roadsAlong(line, alongM)
  if routes.len == 0 and along.len == 0:
    return ""
  let road =
    if routes.len > 0:
      routes[0]
    else:
      along[0].name
  # (a road along the sector, as its own cycleway, is not one that crosses it; the lead and the route's first and last
  # steps, so that a road at the very end is crossed)
  let beside = along.mapIt(it.name) & routes
  let start =
    st.roadCrossing(leadIn & line[0 .. min(1, line.high)], line[0], crossingM, beside)
  let finish = st.roadCrossing(
    line[max(0, line.high - 1) .. ^1] & leadOut, line[^1], crossingM, beside
  )
  nameOf(road, start, finish)

proc nameless(st: Store): seq[int64] {.raises: [StoreError].} =
  st.db.query(
    int64,
    "select s.id from segment s join sector c on c.segment_id = s.id where s.name is null order by s.id",
  )

proc nameSectors*(
    st: Store, r: Roads, n: Names
): Named {.raises: [StoreError, DownloadError].} =
  ## Name the sectors that have no name yet, by the roads, else by what they are in or near (`segments/lastresort`)
  ## (fetched if they are not kept; `--no-network` leaves the sectors whose roads are not kept unnamed, `left`).
  for id in nameless(st):
    let route = tryRoute(st, id)
    if route.isNone:
      result.damaged.add id
      continue
    var name: string
    try:
      name = r.nameOne(st, id, route.get)
      if name.len == 0:
        name = lastResortName(st, r, n, route.get)
    except OfflineError:
      inc result.left
      continue
    setFoundName(st, id, name)
    if name.len > 0:
      inc result.named
    else:
      inc result.nothing

proc namelessCount*(st: Store): int {.raises: [StoreError].} =
  ## The sectors that have no name yet.
  nameless(st).len

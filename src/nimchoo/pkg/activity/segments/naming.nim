## Naming the segments by their ways (`roads`): the cycle route along half or more of the route (within `alongM` of it;
## the most local, if several: "Mapocho 42k", whose ways often have no name), else the road along most of it, then the
## roads at the segment's two junctions: those the ride meets (crosses, or turns off or onto) within `junctionM` of each
## gate, on either side of it (the gates are just inside where the rides come together and part), the most important
## there (by the class of road; not one that lies along the segment, as its own cycleway): "Avenida Holanda: Luis Thayer
## Ojeda → Avenida Los Leones", "Camino al Volcán: from Camino al Toyo", or "Camino a Farellones" with no road met at
## either end (its number tells it from the others of that name: `sectors/ordinal.nim`).  No route nor road along it:
## what it is in or near, or where it is (`sectors/lastresort`).  The roads and routes are fetched when they are not
## kept (`roads.ensureRoads`, `ensureRoutes`); with `--no-network` the segment waits, unnamed (null), for a run that may
## use the network, as does one whose route cannot be read (damaged data), and one whose ways cannot be had (a tile that
## failed): the others are named all the same.
import std/[algorithm, options, sequtils, strformat]
import ../../../core/errors
import ../../library/geo/[box, geo, position]
import ../../resource/db/[statement, store]
import ../../reference/names/countries
import ../../reference/roads/roads
import ../sectors/[edit, lastresort, match, routes]

{.push raises: [].}

const
  alongM = 20.0 ## a road this near the route lies along it
  routeShare = 0.5 ## a cycle route along this share of the route, or more, names it
  junctionM = 100.0
    ## a road the ride meets this near a gate is the junction there (the gates are 50 m inside where the rides come
    ## together and part)
  meetM = 20.0 ## a ride this near a road meets it
  marginM = 100.0 ## round the route and its leads, for the roads to have

type Named* = object
  named*: int ## segments given a name
  left*: int
    ## segments left without a name (null): `--no-network`, and the roads round them not kept
  unreached*: seq[string]
    ## segments left without a name (null) because their ways could not be had: why, for each
  damaged*: seq[int64]
    ## segments whose route cannot be read: left unnamed, to be tried again

func points(p: Path): seq[Position] =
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
): seq[Position] {.raises: [StoreError].} =
  let lead = parseLineString(
    st.db.scalar(
      Option[string],
      "select AsText(" & column & ") from segment where sector_id = :id",
      id = id,
    )
  )
  if lead.isSome:
    result = lead.get.points

func near(points: openArray[Position], at: Position, m: float): seq[Position] =
  ## The points from the first, as long as they are within `m` of `at`.
  for p in points:
    if haversine(p.lon, p.lat, at.lon, at.lat) > m:
      break
    result.add p

func around(before, after: seq[Position], gate: Position): seq[Position] =
  ## The ride near a gate: the end of `before` and the start of `after`, within `junctionM` of it.
  result = near(before.reversed, gate, junctionM).reversed
  result.add near(after, gate, junctionM)

proc nameOne(
    r: Roads, st: Store, id: int64, route: Path
): Option[string] {.raises: [StoreError, DownloadError].} =
  ## The segment's name from its roads (none if none lies along it).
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
    return none(string)
  let road =
    if routes.len > 0:
      routes[0]
    else:
      along[0].name
  # (a road along the segment, as its own cycleway, is not one at a junction)
  let beside = along.mapIt(it.name) & routes
  let start =
    st.roadMeeting(around(leadIn, line, line[0]), line[0], junctionM, meetM, beside)
  let finish =
    st.roadMeeting(around(line, leadOut, line[^1]), line[^1], junctionM, meetM, beside)
  some(nameOf(road, start, finish))

proc nameless(st: Store, only = none(int64)): seq[int64] {.raises: [StoreError].} =
  ## The segments that have no name yet (of `only`, just it, if it has none).
  st.db.query(
    int64,
    """select s.id from sector s join segment c on c.sector_id = s.id
        where s.name is null and (:only is null or s.id = :only) order by s.id""",
    only = only,
  )

proc nameSegments*(
    st: Store,
    r: Roads,
    n: Names,
    only = none(int64),
    progress: proc(done, total: int, soFar: Named) {.closure, raises: [].} = nil,
): Named {.raises: [StoreError].} =
  ## Name the segments that have no name yet (`only`: that one, for `nch segments --auto`), by the roads,
  ## else by what they are in or near (`sectors/lastresort`) (fetched if they are not kept; `--no-network` leaves the
  ## segments whose roads are not kept unnamed, `left`, and ways that cannot be had leave those that need them,
  ## `unreached`).  `progress` is told before each segment how many are done, from 0 (a long wait shows at once).
  let todo = nameless(st, only)
  for k, id in todo:
    if progress != nil:
      progress(k, todo.len, result)
    let route = tryRoute(st, id)
    if route.isNone:
      result.damaged.add id
      continue
    var name: string
    try:
      let byRoads = r.nameOne(st, id, route.get)
      name =
        if byRoads.isSome:
          byRoads.get
        else:
          lastResortName(st, r, n, route.get)
    except OfflineError:
      inc result.left
      continue
    except DownloadError as e:
      result.unreached.add e.msg
      continue
    setFoundName(st, id, name)
    inc result.named

proc namelessCount*(st: Store, only = none(int64)): int {.raises: [StoreError].} =
  ## The segments that have no name yet (of `only`, whether it has none).
  nameless(st, only).len

## Whether sectors lie on one another, asked of SpatiaLite: the share of a route that is within `gateRadius` of another
## (`ST_Buffer`, `ST_Intersection`, `ST_Length`).  Three questions use it, with different limits:
##
##  * `isRepeat`: a climb just found is one that is stored if less than `repeatLimit` of each lies outside the other
##    (only the stored ones the ride earned an effort on are asked);
##  * `alongShare`: how much of a route lies along stored sectors (any of them: `sameWayNear`), for a new segment,
##    which is not made where half of it is a road already known; and `coveredBy`, the stored sectors of which that
##    share lies along a new segment, which replaces them if they were found with less to go on;
##  * `nearCopies`: for the duplicates report, pairs of stored climbs of which less than `nearCopyLimit` of each lies
##    outside the other (a short climb inside a long one is not, and a chain of climbs that each overlap the next is not).
##
## The metres: a pair is projected to the UTM zone of the first (`ST_Transform`), where a buffer of 25 m is 25 m.  Routes
## are simplified to `simplifyM` first (the test is about 25 m, and a route has a point for every 5 m of climbing): that
## halves the time and changed no answer on 183 real climbs.  The buffer has round ends (SpatiaLite has no flat ones): the
## ground just beyond an end counts, which made no difference on the same climbs.  Measured and compared with the code
## these replace.

import std/[math, options]
import ../../../core/errors
import ../../library/geo/geo
import ../../resource/db/[sqltext, statement, store]
import ./[match, routes]

{.push raises: [].}

const
  repeatLimit = 0.5 ## a repeat if less than this fraction of each is outside the other
  nearCopyLimit* = 0.2
    ## a near copy (the duplicates report) if less than this fraction of each is outside the other
  simplifyM = 2.0 ## metres of tolerance in simplifying a route before the buffer
  bufferSegments = 8 ## per quarter circle of a buffer
  padDegrees = 0.001
    ## added to the box of a route to find the others near it (about 100 m, more than `gateRadius` up to latitude 77)

func flat(geom, srid: string): string =
  ## The geometry in metres of that zone, in two dimensions, simplified.
  "ST_Simplify(CastToXY(ST_Transform(" & geom & ", " & srid & ")), :simplify)"

const
  insideShares =
    "ST_Length(ST_Intersection(pa, ST_Buffer(pb, :radius, :segments))) / ST_Length(pa) as sa, " &
    "ST_Length(ST_Intersection(pb, ST_Buffer(pa, :radius, :segments))) / ST_Length(pb) as sb"
    ## the share of each (a, b) that is within the radius of the other

  nearCopiesSql =
    "select aid, bid from (select aid, bid, " & insideShares &
    " from (select a.id aid, b.id bid, " & flat("a.route", "a.srid") & " pa, " &
    flat("b.route", "a.srid") & " pb from (select id, route, " & utmSrid("route") &
    " srid from sector) a join sector b on b.id > a.id and " &
    inBox(
      "b.id", "sector", "route",
      "MbrMinX(a.route) - :pad, MbrMinY(a.route) - :pad, MbrMaxX(a.route) + :pad, MbrMaxY(a.route) + :pad",
    ) & ")) where sa > :keep and sb > :keep order by aid, bid"

  repeatSql =
    "select count(*) from (select " & insideShares & " from (select " &
    flat("s.route", "q.srid") & " pa, " & flat("q.n", "q.srid") & " pb from (select n, " &
    utmSrid("n") &
    " srid from (select GeomFromText(:route, 4326) n)) q join sector s on s.id in (select value from json_each(:among)))) " &
    "where sa > :keep and sb > :keep"

  nearSql =
    "select s.id, AsText(s.route) from sector s where " &
    inBox(
      "s.id",
      "sector",
      "route",
      "MbrMinX(GeomFromText(:route, 4326)) - :pad, MbrMinY(GeomFromText(:route, 4326)) - :pad, " &
        "MbrMaxX(GeomFromText(:route, 4326)) + :pad, MbrMaxY(GeomFromText(:route, 4326)) + :pad",
    ) & " order by s.id" ## the stored sectors near a route

  alongSql =
    "select coalesce(ST_Length(ST_Intersection(q.pa, ST_Union(ST_Buffer(" &
    flat("s.route", "q.srid") &
    ", :radius, :segments)))) / ST_Length(q.pa), 0) from (select " & flat("n", "srid") &
    " pa, srid, n from (select n, " & utmSrid("n") &
    " srid from (select GeomFromText(:route, 4326) n))) q join sector s on s.id in (select value from json_each(:among))"
    ## the share of a route within the radius of the sectors `among`, all together

  coveredSql =
    "select id from (select s.id id, ST_Length(ST_Intersection(" &
    flat("s.route", "q.srid") & ", ST_Buffer(" & flat("q.n", "q.srid") &
    ", :radius, :segments))) / ST_Length(" & flat("s.route", "q.srid") &
    ") share from (select n, " & utmSrid("n") &
    " srid from (select GeomFromText(:route, 4326) n)) q join sector s on s.id in (select value from json_each(:among))) " &
    "where share >= :share order by id"
    ## those of the sectors `among` of which at least `:share` is within the radius of a route

func sameWay*(route, sector: Path): bool =
  ## Whether the route runs along the sector the way the sector goes: of its points within `gateRadius` of it, the last
  ## is further along it than the first.
  if route.len < 2 or sector.len < 2:
    return false
  let pr = projection(route.lon[0], route.lat[0])
  var line: seq[XY]
  for i in 0 ..< sector.len:
    line.add pr.project(sector.lon[i], sector.lat[i])
  var first, last = NaN
  for i in 0 ..< route.len:
    let at = locate(pr.project(route.lon[i], route.lat[i]), line)
    if at.distance <= gateRadius:
      if first.isNaN:
        first = at.along
      last = at.along
  not first.isNaN and last > first

proc sameWayNear*(st: Store, route: Path): seq[int64] {.raises: [StoreError].} =
  ## The stored sectors (retired ones too) near `route` that go its way, by id.  (A road ridden both ways has a sector
  ## each way: the other way is not along it.)
  if route.len < 2:
    return
  for (id, r) in st.db.query(
    tuple[id: int64, route: Option[string]],
    nearSql,
    route = lineStringText(route),
    pad = padDegrees,
  ):
    let path = parseLineString(r)
    if path.isNone:
      raiseStore(damagedRoute("sector " & $id))
    if sameWay(route, path.get):
      result.add id

proc alongShare*(
    st: Store, route: Path, among: seq[int64]
): float {.raises: [StoreError].} =
  ## The share of `route` that lies along the stored sectors `among` (of `sameWayNear`), all together: within
  ## `gateRadius` of one or another.
  if route.len < 2 or among.len == 0:
    return 0.0
  let text = lineStringText(route)
  st.db
    .scalar(
      Option[float],
      alongSql,
      route = text,
      among = jsonList(among),
      simplify = simplifyM,
      radius = gateRadius,
      segments = bufferSegments,
    )
    .get(0.0)

proc nearCopies*(st: Store): seq[tuple[a, b: int64]] {.raises: [StoreError].} =
  ## The pairs of stored climbs (retired ones too) that are near copies of each other, the lower id first.  A climb whose
  ## route cannot be read is damaged data and an error: it must not be taken for one that overlaps nothing.
  let damaged = st.db.scalar(
    int,
    "select count(*) from sector where route is null or ST_NumPoints(route) is null",
  )
  if damaged > 0:
    raiseStore(damagedRoute("a climb"))
  for r in st.db.query(
    tuple[a, b: int64],
    nearCopiesSql,
    simplify = simplifyM,
    radius = gateRadius,
    segments = bufferSegments,
    pad = padDegrees,
    keep = 1.0 - nearCopyLimit,
  ):
    result.add r

proc isRepeat*(
    st: Store, route: Path, among: openArray[int64]
): bool {.raises: [StoreError].} =
  ## Whether `route`, a climb just found, is one of the stored climbs `among` again.
  if route.len < 2 or among.len == 0:
    return false
  st.db.scalar(
    int,
    repeatSql,
    route = lineStringText(route),
    among = jsonList(among),
    simplify = simplifyM,
    radius = gateRadius,
    segments = bufferSegments,
    keep = 1.0 - repeatLimit,
  ) > 0

proc coveredBy*(
    st: Store, route: Path, among: seq[int64], share: float
): seq[int64] {.raises: [StoreError].} =
  ## Those of the stored sectors `among` (of `sameWayNear`) of which at least `share` lies along `route`: within
  ## `gateRadius` of it.
  if route.len < 2 or among.len == 0:
    return
  st.db.query(
    int64,
    coveredSql,
    route = lineStringText(route),
    among = jsonList(among),
    share = share,
    simplify = simplifyM,
    radius = gateRadius,
    segments = bufferSegments,
  )

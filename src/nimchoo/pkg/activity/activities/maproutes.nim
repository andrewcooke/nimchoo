## The routes of the activities as a file for other programs, offered to the map (`map/lines`, `lnRoutes`): GeoJSON,
## made from the data as they are.  (The page draws them from their positions: `maplines.nim`.)

import std/[options, sequtils]
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/time/time
import ../../library/ui/units
import ../../resource/db/statement
import ../../spine/user/session
import ../tags/sport
import ../../view/map/lines
import ./routefeatures

{.push raises: [].}

const
  toleranceM = 5.0
    ## routes are simplified (Douglas-Peucker: `Simplify`, not `SimplifyPreserveTopology`, which is 12 times slower and
    ## a line does not need) so that they stray at most this far
  metresPerDegree = 111320.0

proc routesOf(st: Session, ids: seq[ActivityId]): seq[Route] {.raises: [StoreError].} =
  ## The routes of the activities, oldest first.
  for r in st.db.query(
    tuple[
      id: ActivityId,
      startT: int64,
      sport, name: string,
      distanceM: Option[float],
      geometry: string,
    ],
    "select a.id, a.start_epoch, " & sportSql() &
      ", coalesce(a.name, ''), a.distance_m, " &
      "AsGeoJSON(Simplify(r.geom, :tolerance), 5) " &
      "from activity a join route r on r.activity_id = a.id " &
      "where a.id in (select value from json_each(:ids)) order by a.start_epoch, a.id",
    tolerance = toleranceM / metresPerDegree,
    ids = jsonList(ids),
  ):
    result.add Route(
      id: r.id,
      startT: UnixTime(r.startT),
      sport: sportParts(r.sport).sport,
      name: r.name,
      distanceM: r.distanceM,
      geometry: r.geometry,
    )

proc makeRoutes(st: Session, things: seq[int64]): FileText {.raises: [StoreError].} =
  let ids = things.mapIt(ActivityId(it))
  let routes = routesOf(st, ids)
  let n = ids.len
  if routes.len == 0:
    result.warnings.add (
      if n == 1: ~"the activity has no route (no positions in the file)"
      else: ~"none of the {count(n)} activities has a route (no positions in the files)"
    )
  elif routes.len < n:
    let missing = n - routes.len
    let verb = if missing == 1: "has" else: "have"
    result.warnings.add ~"{count(missing)} of the {count(n)} selected activities {verb} no route (no positions in the files)"
  result.text = featureCollection(routes.mapIt(routeFeature(it)))

proc contributions*(): seq[Contribution] =
  ## The routes, offered to the map.
  @[
    contribute(
      mapLinePoint,
      MapLine(
        name: "routes",
        kind: lnRoutes,
        tables: @["activity", "route", "tagged"],
        routes: makeRoutes,
      ),
    )
  ]

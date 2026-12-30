## The frames of the activities on a map (`map/frames`): the routes of the activities, and how often each place was
## visited (the heat).  Each is a GeoJSON file made from the data as they are, for the activities the map is of; the
## style of each (a template the user can edit) is shipped here, next to the frame.

import std/[options, sequtils, strformat]
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/geo/cells
import ../../library/time/time
import ../../library/ui/units
import ../../resource/cache/unpack
import ../../resource/db/statement
import ../../spine/user/session
import ../tags/sport
import ../../view/map/[frames, geojson]
import ./mapfeatures

{.push raises: [].}

const
  toleranceM = 5.0
    ## routes are simplified (Douglas-Peucker: `Simplify`, not `SimplifyPreserveTopology`, which is 12 times slower and
    ## a line does not need) so that they stray at most this far
  metresPerDegree = 111320.0
  heatLevels* = [0, 3, 6]
    ## the levels of cells the heat is given at, finest first: cells of about 100 m, 870 m and 7 km (the page shows the
    ## one that suits its zoom)

proc routesOf*(st: Session, ids: seq[ActivityId]): seq[Route] {.raises: [StoreError].} =
  ## The routes of the activities, oldest first (the climbs' frame of the rides up them uses it too).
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

proc heatOf(st: Session, ids: seq[ActivityId]): seq[HeatCell] {.raises: [StoreError].} =
  ## How often the activities visited each cell, at each level of `heatLevels`.
  for bits in heatLevels:
    for r in st.db.query(
      tuple[cell: int64, visits, rides: int],
      """select cell_coarse(cell, :bits), count(*), count(distinct activity_id) from route_cell
          where activity_id in (select value from json_each(:ids)) group by 1 order by 1""",
      bits = bits,
      ids = jsonList(ids),
    ):
      result.add HeatCell(
        cell: Cell(r.cell), bits: bits, visits: r.visits, rides: r.rides
      )

proc makeRoutes(st: Session, things: seq[int64]): FrameData {.raises: [StoreError].} =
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
  result.geojson = featureCollection(routes.mapIt(routeFeature(it)))

proc makeHeat(st: Session, things: seq[int64]): FrameData {.raises: [StoreError].} =
  let ids = things.mapIt(ActivityId(it))
  let heat = heatOf(st, ids)
  if heat.len == 0:
    result.warnings.add (
      if ids.len == 1:
      ~"the activity has been through no cell (no positions in the file)"
      else:
        ~"none of the {count(ids.len)} activities has been through a cell (no positions in the files)"
    )
  result.geojson = featureCollection(heat.mapIt(heatFeature(it)))

const
  routesStyle* = Bundle(
    name: "templates/activities-map-routes.json", data: staticRead("map-routes.json")
  ) ## (with its drawing, `routesScript`, used for other routes too: the climbs' rides)
  heatStyle = Bundle(
    name: "templates/activities-map-heat.json", data: staticRead("map-heat.json")
  )
  routesScript* = Bundle(
    name: "templates/activities-map-routes.js", data: staticRead("map-routes.js")
  )
  routesStyleKeys* = @["weight", "opacity", "picked_weight", "others_opacity"]
    ## what the drawing of the routes reads from its style
  routesColours* =
    @[(key: "color", style: "route"), (key: "faint", style: "route+ctxt")]
  heatScript =
    Bundle(name: "templates/activities-map-heat.js", data: staticRead("map-heat.js"))

proc contributions*(): seq[Contribution] =
  ## The frames of the activities, offered to the map.
  @[
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "activities",
        name: "routes",
        summary:
          ~"the route of each activity (several over the same road show as a glow)",
        shown: true,
        tables: @["activity", "route", "tagged"],
        make: makeRoutes,
        style: routesStyle,
        styleKeys: routesStyleKeys,
        colours: routesColours,
        script: some(routesScript),
      ),
    ),
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "activities",
        name: "heat",
        summary: ~"how often each place was visited, in cells of about 100 m, coarser when zoomed out",
        shown: false,
        tables: @["route_cell"],
        make: makeHeat,
        style: heatStyle,
        styleKeys: @["min_opacity", "radius_cells"],
        colours: @[(key: "scale", style: "heat+$")],
        libraries: @["leaflet-heat-js"],
        script: some(heatScript),
      ),
    ),
  ]

## The frames of the climbs, the subject, on a map (`map/frames`): the climbs, with their gates, and the routes of your
## rides that went up them (`sectors.routesOver`).  (On the map of the activities they are places:
## `sectors/mapplaces`.)  The frames only read.  The style is shipped here, next to the frame.

import std/[options, sequtils, strformat, tables]
import ../../../core/[errors, extension, line, markup]
import ../../resource/cache/unpack
import ../../resource/db/statement
import ../../spine/user/session
import ../activities/mapframes as activityFrames
import ../sectors/[display, shown]
import ../sectors/mapfeatures as sectorFeatures
import ../sectors/mapframes as sectorFrames
import ../../view/map/[frames, geojson]
import ./[mapfeatures, sectorkind]

{.push raises: [].}

proc climbsOf(st: Session, sectors: seq[int64]): seq[Climb] {.raises: [StoreError].} =
  ## The climbs, in the order given.
  if sectors.len == 0:
    return
  let names = shownNames(st)
  for id in sectors:
    for r in st.db.query(
      tuple[lengthM, gainM, gradient: float, geometry: string],
      """select s.length_m, c.gain_m, c.gradient_pct, AsGeoJSON(s.route, 5)
          from sector s join climb c on c.sector_id = s.id where s.id = :id""",
      id = id,
    ):
      result.add Climb(
        id: id,
        name: names.getOrDefault(id, notYetNamed),
        lengthM: r.lengthM,
        gainM: r.gainM,
        gradient: r.gradient,
        gates: sectorFeatures.gatesOf(st, id),
        geometry: r.geometry,
      )

proc makeSubjectClimbs(
    st: Session, things: seq[int64]
): FrameData {.raises: [StoreError].} =
  result.geojson = featureCollection(climbsOf(st, things).mapIt(climbFeature(it)))

proc makeSubjectRoutes(
    st: Session, things: seq[int64]
): FrameData {.raises: [StoreError].} =
  routesOver(st, things, climbKind)

const
  subjectTables = @["climb", "sector", "sector_selection"]
    ## what the climbs subject's climbs read (the last by the kind's description of them, which says which are
    ## selected)
  climbColours = @[(key: "color", style: "climb")] & gatesColours
  climbsStyle = Bundle(
    name: "templates/activities-map-climbs.json", data: staticRead("map-climbs.json")
  )

proc contributions*(): seq[Contribution] =
  ## The frames of the climbs, offered to the map.
  @[
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "climbs",
        name: "routes",
        summary: ~"the routes of your rides that went up them",
        shown: false,
        tables: routesOverTables & subjectTables,
        make: makeSubjectRoutes,
        style: routesStyle,
        styleKeys: routesStyleKeys,
        colours: routesColours,
        script: some(routesScript),
      ),
    ),
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "climbs",
        name: "climbs",
        summary: ~"the climbs of the selection",
        shown: true,
        tables: subjectTables,
        make: makeSubjectClimbs,
        style: climbsStyle,
        styleKeys: sectorsStyleKeys,
        colours: climbColours,
        script: some(sectorsScript),
      ),
    ),
  ]

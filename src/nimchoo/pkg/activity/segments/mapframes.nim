## The frames of the segments subject on a map (`map/frames`): the segments, drawn as bands beside the road as the
## climbs are (`sectors.sectorsScript`, in the segments' colours), their gates (drawn as `sectors` draws gates), and the
## routes of your rides over them (`sectors.routesOver`).  The frames only read.  The style is shipped here, next to the
## frame.

import std/[options, sequtils, tables]
import ../../../core/[errors, extension, markup]
import ../../resource/cache/unpack
import ../../resource/db/statement
import ../../spine/user/session
import ../activities/mapframes as activityFrames
import ../sectors/[display, mapfeatures, shown]
import ../sectors/mapframes as sectorFrames
import ../../view/map/[frames, geojson]
import ./[mapfeatures, sectorkind]

{.push raises: [].}

proc segmentsOf(
    st: Session, sectors: seq[int64]
): seq[Segment] {.raises: [StoreError].} =
  ## The segments, in the order given.
  if sectors.len == 0:
    return
  let names = shownNames(st)
  for id in sectors:
    for r in st.db.query(
      tuple[lengthM: float, geometry: string],
      """select s.length_m, AsGeoJSON(s.route, 5)
          from sector s join segment g on g.sector_id = s.id where s.id = :id""",
      id = id,
    ):
      result.add Segment(
        id: id,
        name: names.getOrDefault(id, notYetNamed),
        lengthM: r.lengthM,
        geometry: r.geometry,
      )

proc makeSegments(st: Session, things: seq[int64]): FrameData {.raises: [StoreError].} =
  result.geojson = featureCollection(segmentsOf(st, things).mapIt(segmentFeature(it)))

proc makeGates(st: Session, things: seq[int64]): FrameData {.raises: [StoreError].} =
  result.geojson = featureCollection(
    sectorFrames.gatesOf(st, things, @[segmentKind]).mapIt(gateFeature(it))
  )

proc makeRoutes(st: Session, things: seq[int64]): FrameData {.raises: [StoreError].} =
  routesOver(st, things, segmentKind)

const
  subjectTables = @["segment", "sector", "sector_selection"]
    ## what the segments subject's segments and gates read (the last by the kind's description of them, which says which
    ## are selected)
  segmentsStyle = Bundle(
    name: "templates/activities-map-segments.json",
    data: staticRead("map-segments.json"),
  )

proc contributions*(): seq[Contribution] =
  ## The frames of the segments subject.
  @[
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "segments",
        name: "routes",
        summary: ~"the routes of your rides over them",
        shown: false,
        tables: routesOverTables & subjectTables,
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
        subject: "segments",
        name: "segments",
        summary: ~"the segments of the selection",
        shown: true,
        tables: subjectTables,
        make: makeSegments,
        style: segmentsStyle,
        styleKeys: sectorsStyleKeys,
        colours: @[(key: "color", style: "segment")],
        script: some(sectorsScript),
      ),
    ),
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "segments",
        name: "gates",
        summary: ~"the start and finish line of each of them",
        shown: false,
        tables: subjectTables,
        make: makeGates,
        style: gatesStyle,
        styleKeys: gatesStyleKeys,
        colours: gatesColours,
        script: some(gatesScript),
      ),
    ),
  ]

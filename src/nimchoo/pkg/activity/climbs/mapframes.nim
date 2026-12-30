## The frames of the climbs on a map (`map/frames`).  For the activities: the climbs selected that they went up;
## `climbs` supports that subject, it does not manage it, and a note says when some
## activities have no climbs worked out (the import and `nch climbs` do that).  (Their gates and efforts are frames of
## `sectors`.)  For the climbs, the subject it manages: the climbs, their gates (drawn as
## `sectors` draws gates), and the routes of your rides that went up them (`sectors.routesOver`).  The
## frames only read.  The style of each is shipped here, next to the frame.

import std/[options, sequtils, strformat, tables]
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/ui/units
import ../../resource/cache/unpack
import ../../resource/db/statement
import ../../spine/user/session
import ../activities/mapframes as activityFrames
import ../sectors/[display, mapfeatures, shown]
import ../sectors/chosen as sectorsChosen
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
        geometry: r.geometry,
      )

proc unworked(st: Session, ids: seq[ActivityId]): seq[Line] {.raises: [StoreError].} =
  ## A note when some of the activities have no climbs worked out: a frame only reads them, the import and `nch climbs`
  ## work them out.
  let n = st.db.scalar(
    int,
    """select count(*) from activity where id in (select value from json_each(:ids))
        and id not in (select activity_id from climbs_done)""",
    ids = jsonList(ids),
  )
  if n > 0:
    let what = count(n) & (if n == 1: " activity has" else: " activities have")
    result.add ~"{what} no climbs worked out (run `nch climbs` to work them out)"

proc makeClimbs(st: Session, things: seq[int64]): FrameData {.raises: [StoreError].} =
  let ids = things.mapIt(ActivityId(it))
  result.warnings = unworked(st, ids)
  result.geojson = featureCollection(
    climbsOf(st, chosenOfActivities(st, climbKind, ids)).mapIt(climbFeature(it))
  )

# --- the climbs subject

proc makeSubjectClimbs(
    st: Session, things: seq[int64]
): FrameData {.raises: [StoreError].} =
  result.geojson = featureCollection(climbsOf(st, things).mapIt(climbFeature(it)))

proc makeSubjectGates(
    st: Session, things: seq[int64]
): FrameData {.raises: [StoreError].} =
  result.geojson = featureCollection(
    sectorFrames.gatesOf(st, things, @[climbKind]).mapIt(gateFeature(it))
  )

proc makeSubjectRoutes(
    st: Session, things: seq[int64]
): FrameData {.raises: [StoreError].} =
  routesOver(st, things, climbKind)

const
  climbTables = @[
    "activity", "climb", "climbs_done", "effort", "sector", "sector_selection"
  ] ## what the climbs frame of the activities reads (it works nothing out)
  subjectTables = @["climb", "sector", "sector_selection"]
    ## what the climbs subject's climbs and gates read (the last by the kind's description of them, which says which are
    ## selected)
  climbColours =
    @[(key: "color", style: "climb"), (key: "cursor", style: "climb+cursor")]
  climbsStyle = Bundle(
    name: "templates/activities-map-climbs.json", data: staticRead("map-climbs.json")
  )

proc contributions*(): seq[Contribution] =
  ## The frames of the climbs, offered to the map for the activities.
  @[
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "activities",
        name: "climbs",
        summary: ~"the climbs of the selection that the activities went up",
        shown: true,
        tables: climbTables,
        make: makeClimbs,
        style: climbsStyle,
        styleKeys: sectorsStyleKeys,
        colours: climbColours,
        script: some(sectorsScript),
      ),
    ),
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
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "climbs",
        name: "gates",
        summary: ~"the start and finish line of each of them",
        shown: false,
        tables: subjectTables,
        make: makeSubjectGates,
        style: gatesStyle,
        styleKeys: gatesStyleKeys,
        colours: gatesColours,
        script: some(gatesScript),
      ),
    ),
  ]

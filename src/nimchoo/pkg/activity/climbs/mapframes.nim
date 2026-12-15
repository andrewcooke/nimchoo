## The frames of the climbs on a map (`map/frames`).  For the activities: the climbs the selected activities went up;
## `climbs` supports that subject, it does not manage it (the selection is the activities'), and a note says when some
## activities have no climbs worked out (the import and `nch climbs` do that).  (Their gates and efforts are frames of
## `sectors`.)  For the climbs, the subject it manages: the climbs of the climbs selection, their gates (drawn as
## `sectors` draws gates), and the routes of your rides that went up them (drawn as the activities' routes are).  The
## frames only read.  The style of each is shipped here, next to the frame.

import std/[options, sequtils, strformat, tables]
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/ui/units
import ../../resource/cache/unpack
import ../../resource/db/statement
import ../../spine/selection/selection
import ../../spine/user/session
import ../activities/mapfeatures as activityFeatures
import ../activities/mapframes as activityFrames
import ../sectors/[display, mapfeatures, shown]
import ../sectors/mapframes as sectorFrames
import ../../view/map/[frames, geojson]
import ./[attempts, chosen, mapfeatures, sectorkind]

{.push raises: [].}

proc climbsOf(st: Session, sectors: seq[int64]): seq[Climb] {.raises: [StoreError].} =
  ## The climbs, in the order given.
  if sectors.len == 0:
    return
  let names = shownNames(st)
  for id in sectors:
    for r in st.db.query(
      tuple[lengthM, gainM, gradient: float, category: Option[string], geometry: string],
      """select s.length_m, c.gain_m, c.gradient_pct, c.category, AsGeoJSON(s.route, 5)
          from sector s join climb c on c.sector_id = s.id where s.id = :id""",
      id = id,
    ):
      result.add Climb(
        id: id,
        name: names.getOrDefault(id, notYetNamed),
        category: r.category,
        lengthM: r.lengthM,
        gainM: r.gainM,
        gradient: r.gradient,
        geometry: r.geometry,
      )

proc unworked(st: Session, ids: seq[ActivityId]): seq[Line] {.raises: [StoreError].} =
  ## A note when some of the activities have no climbs worked out: a frame only reads them, the import and `nch climbs` work
  ## them out.
  let n = st.db.scalar(
    int,
    """select count(*) from activity where id in (select value from json_each(:ids))
        and id not in (select activity_id from climbs_done)""",
    ids = jsonList(ids),
  )
  if n > 0:
    let what = count(n) & (if n == 1: " activity has" else: " activities have")
    result.add ~"{what} no climbs worked out (run `nch climbs` to work them out)"

proc makeClimbs(st: Session): FrameData {.raises: [StoreError].} =
  let ids = selectedIds(st)
  result.warnings = unworked(st, ids)
  result.geojson =
    featureCollection(climbsOf(st, climbsOfActivities(st, ids)).mapIt(climbFeature(it)))

# --- the climbs subject: the climbs selection

proc makeChosenClimbs(st: Session): FrameData {.raises: [StoreError].} =
  result.geojson =
    featureCollection(climbsOf(st, chosenClimbs(st)).mapIt(climbFeature(it)))

proc makeChosenGates(st: Session): FrameData {.raises: [StoreError].} =
  result.geojson = featureCollection(
    sectorFrames.gatesOf(st, chosenClimbs(st), @[climbKind]).mapIt(gateFeature(it))
  )

proc ridesUp(
    st: Session, sectors: seq[int64]
): seq[ActivityId] {.raises: [StoreError].} =
  ## The user's activities that have an effort on any of the climbs, oldest first.
  st.db.query(
    ActivityId,
    """select a.id from activity a join file f on f.id = a.file_id
        where f.user_id = :userId and exists (select 1 from effort e
          where e.activity_id = a.id and e.sector_id in (select value from json_each(:sectors)))
        order by a.start_epoch, a.id""",
    userId = st.userId,
    sectors = jsonList(sectors),
  )

proc makeChosenRoutes(st: Session): FrameData {.raises: [StoreError].} =
  let rides = ridesUp(st, chosenClimbs(st))
  let routes = routesOf(st, rides)
  if rides.len == 0:
    result.warnings.add ~"you have ridden none of the selected climbs"
  result.geojson = featureCollection(routes.mapIt(routeFeature(it)))

const
  climbTables = @[
    "activity", "climb", "climbs_done", "effort", "sector", "activity_selection"
  ] ## what the climbs frame of the activities reads (it works nothing out)
  chosenTables = @["climb", "sector_selection", "sector"]
    ## what the climbs subject's climbs and gates read
  climbsStyle = Bundle(
    name: "templates/activities-map-climbs.json", data: staticRead("map-climbs.json")
  )
  climbsScript = Bundle(
    name: "templates/activities-map-climbs.js", data: staticRead("map-climbs.js")
  )

proc contributions*(): seq[Contribution] =
  ## The frames of the climbs, offered to the map for the activities.
  @[
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "activities",
        name: "climbs",
        summary: ~"the climbs the activities went up",
        shown: true,
        readsSelection: true,
        tables: climbTables,
        make: makeClimbs,
        style: climbsStyle,
        styleKeys: @["color", "opacity", "width_m", "gap_m", "lane_m"],
        script: some(climbsScript),
      ),
    ),
    # (the routes first: the climbs are drawn beside their threads, from the spread the routes' drawing says)
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "climbs",
        name: "routes",
        summary: ~"the routes of your rides that went up them",
        shown: false,
        readsSelection: true,
        tables: @[
          "activity", "activity_tag", "climb", "sector_selection", "effort", "file",
          "route", "sector",
        ],
        make: makeChosenRoutes,
        style: routesStyle,
        styleKeys: routesStyleKeys,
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
        readsSelection: true,
        tables: chosenTables,
        make: makeChosenClimbs,
        style: climbsStyle,
        styleKeys: @["color", "opacity", "width_m", "gap_m", "lane_m"],
        script: some(climbsScript),
      ),
    ),
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "climbs",
        name: "gates",
        summary: ~"the start and finish line of each of them",
        shown: false,
        readsSelection: true,
        tables: chosenTables,
        make: makeChosenGates,
        style: gatesStyle,
        styleKeys: gatesStyleKeys,
        script: some(gatesScript),
      ),
    ),
  ]

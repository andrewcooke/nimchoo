## The frames of sectors on the map of the activities (`map/frames`): the gates of the sectors the
## activities have efforts on (the lines a ride has to cross), and the part of each ride that is an effort.  Each
## sector's kind (`sectors/kinds`) says what it is called; the frames only read.  The gates are drawn by the frames of
## a kind too (`gatesOf`, `gatesStyle`, `gatesScript`: the climbs subject's), and so are the routes of the rides over a
## kind's sectors (`routesOver`, drawn as the activities' routes are) and the sectors themselves, as bands beside
## the road in the kind's colours (`sectorsScript`, `sectorsStyleKeys`).  The style of each is shipped here, next to
## the frame.

import std/[options, sequtils, tables]
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/ride/coord
import ../../resource/cache/unpack
import ../../resource/db/[sqltext, statement]
import ../../spine/series/stored as series
import ../../spine/user/session
import ../activities/mapfeatures as activityFeatures
import ../activities/mapframes as activityFrames
import ../../view/map/[frames, geojson]
import ./[kinds, mapfeatures, match, routes]

{.push raises: [].}

proc kinded(
    st: Session, ids: seq[int64], kinds: seq[SectorKind]
): Table[int64, Kinded] {.raises: [StoreError].} =
  ## The sectors that are of one of the kinds, each named as shown, with its kind's names.
  for kind in kinds:
    for d in kind.describe(st, ids):
      result[d.id] =
        Kinded(id: d.id, name: d.cells[0].plainText, one: kind.one, many: kind.name)

proc sectorsOfActivities(
    st: Session, activities: seq[ActivityId]
): seq[int64] {.raises: [StoreError].} =
  ## The sectors (not retired) that the activities have efforts on.
  if activities.len == 0:
    return
  st.db.query(
    int64,
    """select s.id from sector s where s.retired = 0 and exists (select 1 from effort e
        where e.sector_id = s.id and e.activity_id in (select value from json_each(:ids))) order by s.id""",
    ids = jsonList(activities),
  )

proc gatesOf*(
    st: Session, sectors: seq[int64], kinds: seq[SectorKind]
): seq[GateLine] {.raises: [StoreError].} =
  ## The two gates of each of the sectors that is of one of the kinds (the lines `overPaths` counts a pass across): a
  ## subject of one kind asks only its own, so reads only its tables.
  let known = kinded(st, sectors, kinds)
  for id in sectors:
    if id in known:
      let (s, g) = (known.getOrDefault(id), gateLines(readRoute(st, id)))
      if g.isSome:
        result.add GateLine(sector: s, start: true, ends: g.get.start)
        result.add GateLine(sector: s, start: false, ends: g.get.finish)

func effortPath*(
    positions: seq[Coord], startT, finishT: float
): seq[tuple[lon, lat: float]] =
  ## The line of an effort: a point at exactly the start time and one at the finish time (where the gates were crossed),
  ## each between the two positions either side of it, and the positions in between.  A time outside the positions is
  ## taken at the first or last one (never beyond the ride).  Positions are in time order.
  if positions.len == 0:
    return
  func at(t: float): tuple[lon, lat: float] =
    if t <= float(positions[0].t):
      return (positions[0].lon, positions[0].lat)
    for k in 1 .. positions.high:
      let (a, b) = (positions[k - 1], positions[k])
      if t <= float(b.t):
        let f = (t - float(a.t)) / (float(b.t) - float(a.t))
        return (a.lon + (b.lon - a.lon) * f, a.lat + (b.lat - a.lat) * f)
    (positions[^1].lon, positions[^1].lat)

  result.add at(startT)
  for c in positions:
    if float(c.t) > startT and float(c.t) < finishT:
      result.add (c.lon, c.lat)
  result.add at(finishT)

proc effortsOf(
    st: Session, ids: seq[ActivityId]
): seq[EffortLine] {.raises: [StoreError].} =
  ## The part of each ride that is a stored effort on a sector of a kind: from where it crossed the start gate to where
  ## it crossed the finish gate (`effortPath`).  The efforts come by activity, so each ride's positions are read once.
  let known =
    kinded(st, sectorsOfActivities(st, ids), st.extensions.get(sectorKindPoint))
  var positions: seq[Coord]
  var readFor = -1'i64
  for e in st.db.query(
    tuple[sectorId, activityId: int64, startT, finishT, elapsedS, startM: float],
    """select sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m from effort
        where activity_id in (select value from json_each(:ids)) order by activity_id, start_epoch, sector_id""",
    ids = jsonList(ids),
  ):
    if e.sectorId notin known:
      continue
    if e.activityId != readFor:
      positions = readPositions(st.db, ActivityId(e.activityId))
      readFor = e.activityId
    result.add EffortLine(
      activityId: ActivityId(e.activityId),
      sector: known.getOrDefault(e.sectorId),
      startT: e.startT,
      finishT: e.finishT,
      elapsedS: e.elapsedS,
      startM: e.startM,
      points: effortPath(positions, e.startT, e.finishT),
    )

proc ridesOver(
    st: Session, sectors: seq[int64]
): seq[ActivityId] {.raises: [StoreError].} =
  ## The user's activities that have an effort on any of the sectors, oldest first.
  st.db.query(
    ActivityId,
    """select a.id from activity a join file f on f.id = a.file_id
        where f.user_id = :userId and exists (select 1 from effort e
          where e.activity_id = a.id and e.sector_id in (select value from json_each(:sectors)))
        order by a.start_epoch, a.id""",
    userId = st.userId,
    sectors = jsonList(sectors),
  )

proc routesOver*(
    st: Session, sectors: seq[int64], kind: SectorKind
): FrameData {.raises: [StoreError].} =
  ## The frame of the routes of the user's rides over the sectors (of a kind), drawn as the activities'
  ## routes are (`routesStyle`, `routesScript`), with a note when they rode none.
  let rides = ridesOver(st, sectors)
  if rides.len == 0:
    let what = kind.name
    result.warnings.add (
      if sectors.len == 1: ~"you have not ridden the {kind.one}"
      else: ~"you have ridden none of the selected {what}"
    )
  result.geojson = featureCollection(routesOf(st, rides).mapIt(routeFeature(it)))

proc makeGates(st: Session, things: seq[int64]): FrameData {.raises: [StoreError].} =
  result.geojson = featureCollection(
    gatesOf(
      st,
      sectorsOfActivities(st, things.mapIt(ActivityId(it))),
      st.extensions.get(sectorKindPoint),
    )
      .mapIt(gateFeature(it))
  )

proc makeEfforts(st: Session, things: seq[int64]): FrameData {.raises: [StoreError].} =
  result.geojson = featureCollection(
    effortsOf(st, things.mapIt(ActivityId(it))).mapIt(effortFeature(it))
  )

const
  frameTables = @["activity", "effort", "sector", "series"]
    ## what the two frames read, besides the tables of each kind (`SectorKind.tables`)
  routesOverTables* = @["activity", "effort", "file", "route", "tagged"]
    ## what `routesOver` reads, besides what chose the sectors
  gatesStyle* = Bundle(
    name: "templates/activities-map-gates.json", data: staticRead("map-gates.json")
  )
  effortsStyle = Bundle(
    name: "templates/activities-map-efforts.json", data: staticRead("map-efforts.json")
  )
  gatesScript* =
    Bundle(name: "templates/activities-map-gates.js", data: staticRead("map-gates.js"))
  effortsScript = Bundle(
    name: "templates/activities-map-efforts.js", data: staticRead("map-efforts.js")
  )
  gatesStyleKeys* = @["weight", "opacity"]
  gatesColours* = @[(key: "start", style: "start"), (key: "finish", style: "finish")]
  sectorsScript* = Bundle(
    name: "templates/activities-map-sectors.js", data: staticRead("map-sectors.js")
  )
    ## the drawing of a kind's sectors, whose features have an id, a name, a length_m and facts (for the popup)
  sectorsStyleKeys* = @["opacity", "others_opacity", "width_m", "gap_m", "lane_m"]
    ## the keys of a kind's style that `sectorsScript` reads

proc contributions*(): seq[Contribution] =
  ## The frames of the sectors, offered to the map for the activities.
  @[
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "activities",
        name: "gates",
        summary: ~"the start and finish line of each climb and segment the activities have an effort on (for looking at how they are matched)",
        shown: false,
        tables: frameTables,
        make: makeGates,
        style: gatesStyle,
        styleKeys: gatesStyleKeys,
        colours: gatesColours,
        script: some(gatesScript),
      ),
    ),
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "activities",
        name: "efforts",
        summary: ~"the part of each ride between the start and finish times of its efforts on climbs and segments (for looking at how they are matched, with a few activities)",
        shown: false,
        tables: frameTables,
        make: makeEfforts,
        style: effortsStyle,
        styleKeys: @["weight", "opacity", "radius"],
        colours: gatesColours & @[(key: "color", style: "effort")],
        script: some(effortsScript),
      ),
    ),
  ]

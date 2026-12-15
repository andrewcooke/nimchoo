## The frames of segments on the map of the activities (`map/frames`): the gates of the segments the selected
## activities have efforts on (the lines a ride has to cross), and the part of each ride that is an effort.  Each
## segment's kind (`segments/kinds`) says what it is called; the frames only read.  The gates are drawn by the frames of
## a kind too (`gatesOf`, `gatesStyle`, `gatesScript`: the climbs subject's).  The style of each is shipped here, next
## to the frame.

import std/[options, sequtils, tables]
import ../../../core/[errors, extension, ids, markup]
import ../../library/ride/coord
import ../../resource/cache/unpack
import ../../resource/db/[sqltext, statement]
import ../../spine/selection/selection
import ../../spine/series/stored as series
import ../../spine/user/session
import ../../view/map/[frames, geojson]
import ./[kinds, mapfeatures, match, routes]

{.push raises: [].}

proc kinded(
    st: Session, ids: seq[int64], kinds: seq[SegmentKind]
): Table[int64, Kinded] {.raises: [StoreError].} =
  ## The segments that are of one of the kinds, each named as shown, with its kind's names.
  for kind in kinds:
    for d in kind.describe(st, ids):
      result[d.id] = Kinded(id: d.id, name: d.cells[0], one: kind.one, many: kind.name)

proc segmentsOfActivities(
    st: Session, activities: seq[ActivityId]
): seq[int64] {.raises: [StoreError].} =
  ## The segments (not retired) that the activities have efforts on.
  if activities.len == 0:
    return
  st.db.query(
    int64,
    """select s.id from segment s where s.retired = 0 and exists (select 1 from effort e
        where e.segment_id = s.id and e.activity_id in (select value from json_each(:ids))) order by s.id""",
    ids = jsonList(activities),
  )

proc gatesOf*(
    st: Session, segments: seq[int64], kinds: seq[SegmentKind]
): seq[GateLine] {.raises: [StoreError].} =
  ## The two gates of each of the segments that is of one of the kinds (the lines `overPaths` counts a pass across): a
  ## subject of one kind asks only its own, so reads only its tables.
  let known = kinded(st, segments, kinds)
  for id in segments:
    if id in known:
      let (s, g) = (known.getOrDefault(id), gateLines(readRoute(st, id)))
      if g.isSome:
        result.add GateLine(segment: s, start: true, ends: g.get.start)
        result.add GateLine(segment: s, start: false, ends: g.get.finish)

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
  ## The part of each ride that is a stored effort on a segment of a kind: from where it crossed the start gate to where
  ## it crossed the finish gate (`effortPath`).  The efforts come by activity, so each ride's positions are read once.
  let known =
    kinded(st, segmentsOfActivities(st, ids), st.extensions.get(segmentKindPoint))
  var positions: seq[Coord]
  var readFor = -1'i64
  for e in st.db.query(
    tuple[segmentId, activityId: int64, startT, finishT, elapsedS, startM: float],
    """select segment_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m from effort
        where activity_id in (select value from json_each(:ids)) order by activity_id, start_epoch, segment_id""",
    ids = jsonList(ids),
  ):
    if e.segmentId notin known:
      continue
    if e.activityId != readFor:
      positions = readPositions(st.db, ActivityId(e.activityId))
      readFor = e.activityId
    result.add EffortLine(
      activityId: ActivityId(e.activityId),
      segment: known.getOrDefault(e.segmentId),
      startT: e.startT,
      finishT: e.finishT,
      elapsedS: e.elapsedS,
      startM: e.startM,
      points: effortPath(positions, e.startT, e.finishT),
    )

proc makeGates(st: Session): FrameData {.raises: [StoreError].} =
  result.geojson = featureCollection(
    gatesOf(
      st, segmentsOfActivities(st, selectedIds(st)), st.extensions.get(segmentKindPoint)
    )
      .mapIt(gateFeature(it))
  )

proc makeEfforts(st: Session): FrameData {.raises: [StoreError].} =
  result.geojson =
    featureCollection(effortsOf(st, selectedIds(st)).mapIt(effortFeature(it)))

const
  frameTables = @["activity", "activity_selection", "effort", "segment", "series"]
    ## what the two frames read, besides the tables of each kind (`SegmentKind.tables`)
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
  gatesStyleKeys* = @["start", "finish", "weight", "opacity"]

proc contributions*(): seq[Contribution] =
  ## The frames of the segments, offered to the map for the activities.
  @[
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "activities",
        name: "gates",
        summary: ~"the start and finish line of each segment the activities have an effort on (for looking at how segments are matched)",
        shown: false,
        readsSelection: true,
        tables: frameTables,
        make: makeGates,
        style: gatesStyle,
        styleKeys: gatesStyleKeys,
        script: some(gatesScript),
      ),
    ),
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "activities",
        name: "efforts",
        summary: ~"the part of each ride between the start and finish times of its efforts on segments (for looking at how segments are matched, with a few activities)",
        shown: false,
        readsSelection: true,
        tables: frameTables,
        make: makeEfforts,
        style: effortsStyle,
        styleKeys: @["color", "weight", "opacity", "start", "finish", "radius"],
        script: some(effortsScript),
      ),
    ),
  ]

## The inside of an activity, as a subject (`activity`, beside `activities`): its altitude and its channels (heart rate,
## speed, ...) over its own time, offered to `plot/frames` on the axis of one activity.  The things to show are the selected
## activities, one by one (`pickActivities`, the newest first): the page ticks the newest, and overlays those ticked, each
## from its start.  A line breaks at the ride's breaks of the kinds over time (`timeBreaks`: manual, carried, pause, as
## the import stored them in `ride_break`), so that a pause is a gap; not at a blink (noise) nor at a GPS error (nothing
## is missing in time).  A frame is made for each channel of the list (`channels/kinds.nim`), so a channel added there is
## drawn here with no more code.  The speed is drawn in km/h and the distance in km (`shownAs`); the distance is the
## device's, else the distance along the positions, and can be the x axis (`along`): the device's distance does not
## advance while the timer is off, so on that axis every break is a gap of no width.  The cadence of an activity on foot
## (a run, a walk) is drawn as steps a minute (`steps`, twice what the device records: the FIT standard counts one foot's
## strides), with the device's doublings undone (`channels/cadence`), so the cadence frame holds every other sport, in rpm,
## and each axis has one unit.  The breaks themselves are a frame of
## rules (`breaks`, `breakStyles`): a GPS error a red line; carried and manual bands, orange and green; a pause a grey
## band darker the longer it is, with one ride ticked only.

import std/[math, options, sequtils, strutils, times]
import ../../core/[errors, extension, ids]
import ../altitude/[blend, stored]
import ../channels/[cadence, kinds, stored]
import ../db/statement
import ../fit/time
import ../geo/geo
import ../importer/[describe, stretch, track]
import ../plot/frames
import ../selection/selection
import ../subject/subjects
import ../tags/sport
import ../../core/markup
import ../user/session

{.push raises: [].}

proc pickActivities(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The selected activities, the newest first, each with when it started and what it is called.
  let zone = local()
  for (id, start, place, name) in st.db.query(
    (int64, int64, Option[string], Option[string]),
    """select a.id, a.start_epoch, a.start_place, a.name from activity a
        join activity_selection s on s.activity_id = a.id and s.user_id = :userId
        order by a.start_epoch desc, a.id desc""",
    userId = st.userId,
  ):
    let where = whereText(place.get(""), name.get(""))
    let label =
      dateTimeText(UnixTime(start), zone) & (if where.len > 0: " " & where
      else: "")
    result.add Pick(id: id, start: start, label: label)

proc selected(st: Session): int {.raises: [StoreError].} =
  selectedIds(st).len

const activitySubject = Subject(
  name: "activity",
  summary: ~"the inside of each selected activity, over its own time (tick them on the page; see `nch activities --select`)",
  selected: selected,
  emptyHint: ~"see `nch activities --select`",
  pick: some[PickList](pickActivities),
)

func breakAt*(points: seq[Point], breaks: seq[Break]): seq[Point] =
  ## The points with a NaN between two that have a break of `timeBreaks` between them (nothing was recorded there), so
  ## that the line breaks.  Both in time order.
  var k = 0
  for i, (t, v) in points:
    if i > 0:
      let before = points[i - 1][0]
      while k < breaks.len and int64(breaks[k].endT) <= before:
        inc k
      var j = k
      while j < breaks.len and int64(breaks[j].startT) < t:
        if breaks[j].kind in timeBreaks:
          result.add (t, NaN)
          break
        inc j
    result.add (t, v)

proc seriesOf(
    st: Session, id: ActivityId, named: openArray[(string, seq[Point])]
): PlotData {.raises: [StoreError].} =
  ## Each series that has points, broken where the activity has a break of the kinds a line breaks at.
  if named.anyIt(it[1].len > 0):
    let (_, breaks) = readBreaks(st.db, id)
    for (name, points) in named:
      if points.len > 0:
        result.series.add Series(name: name, points: breakAt(points, breaks))

proc seriesOf(
    st: Session, id: ActivityId, points: seq[Point]
): PlotData {.raises: [StoreError].} =
  seriesOf(st, id, [("default", points)])

const
  recordedOpacity = 0.3
    ## what a device recorded, beside what is shown from it, is always the lightest line (the author, 2026-11-30)
  deviceSeries = "device"
    ## what the device recorded, faint beside what is shown: the altitude beside the ride's, a cadence on foot beside it
    ## undoubled
  terrainSeries = "terrain" ## the height of the ground under the ride, faint beside it
  altitudeLines = @[
    LineStyle(series: deviceSeries, opacity: recordedOpacity, alone: true),
    LineStyle(series: terrainSeries, opacity: 0.6, alone: true),
  ]
    ## the two the ride's altitude is made from, faint and with one ride only (the author, 2026-11-30: to see what the
    ## blend keeps and what it drops); the device's the lighter, as what a device recorded always is

func flatPoints(stretches: seq[seq[Height]]): seq[Point] =
  for stretch in stretches:
    for (t, v) in stretch:
      result.add (int64(t), v)

proc makeAltitude(
    st: Session, id: ActivityId
): PlotData {.nimcall, raises: [StoreError].} =
  ## The ride's altitude (`altitude`: the device's and the terrain's blended), in its stretches of riding, and the two it is
  ## made from, as they are (`altitudeLines`); nothing for a ride whose heights of the ground are not stored yet (never the
  ## device's alone: that would be a second altitude).
  let layers = rideLayers(st.db, id)
  if layers.isNone:
    return
  var ride: seq[Point]
  for stretch in layers.get.ride:
    for c in stretch:
      if c.alt.isSome:
        ride.add (int64(c.t), c.alt.get)
  seriesOf(
    st,
    id,
    [
      ("default", ride),
      (deviceSeries, flatPoints(layers.get.device)),
      (terrainSeries, flatPoints(layers.get.ground)),
    ],
  )

func shownAs*(ch: ChannelKind): tuple[unit: string, factor: float] =
  ## How a channel is drawn: the unit, and what its value (in the channel's own unit) is multiplied by to give it.
  case ch
  of chSpeed:
    ("km/h", 3.6)
  of chDistance:
    ("km", 0.001)
  of chHeartRate, chCadence, chTemperature, chPower:
    (specs[ch].unit, 1.0)

const footSports = ["running", "walking", "hiking"]
  ## the sports on foot, whose cadence is a step counter's (the FIT standard counts one foot's strides a minute)

proc isOnFoot(st: Session, id: ActivityId): bool {.raises: [StoreError].} =
  ## Whether the activity is on foot (its sport: `tags/sport`).
  let text = st.db.scalar(string, "select " & sportSql(":id"), id = id)
  sportParts(text).sport in footSports

const
  zeroSeries = "zero"
    ## the readings of a cadence that are 0 (coasting, standing): drawn lighter
  zeroLines = @[LineStyle(series: zeroSeries, opacity: 0.3, alone: false)]
    ## (the author, 2026-11-30: zeros lighter, not left out, which hides coasting, nor in full, which is busy)

proc cadenceOf(
    st: Session, id: ActivityId, onFoot: bool, factor: float
): PlotData {.raises: [StoreError].} =
  ## The cadence, times `factor`, if the activity is on foot (`onFoot`) or is not (not `onFoot`); else nothing.  On foot
  ## the device's doublings are undone (`channels/cadence`), and what it recorded is a faint line beside.
  if isOnFoot(st, id) != onFoot:
    return
  # (each a line of its own, broken where the other has its readings, so that one stretch of zeros is not joined to the
  # next)
  func breakOff(line: var seq[Point], t: int64) =
    if line.len > 0 and not line[^1][1].isNaN:
      line.add (t, NaN)

  let recorded = readChannel(st.db, id, chCadence)
  let shown =
    if onFoot:
      undoubled(recorded)
    else:
      recorded
  var moving, still, device: seq[Point]
  for i, (t, v) in shown:
    if v > 0:
      moving.add (int64(t), v * factor)
      still.breakOff(int64(t))
      if onFoot:
        device.add (int64(t), recorded[i][1] * factor)
    else:
      still.add (int64(t), 0.0)
      moving.breakOff(int64(t))
      device.breakOff(int64(t))
  seriesOf(st, id, [("default", moving), (zeroSeries, still), (deviceSeries, device)])

proc makeCadence(
    st: Session, id: ActivityId
): PlotData {.nimcall, raises: [StoreError].} =
  ## The cadence in rpm, of anything not on foot.
  cadenceOf(st, id, false, 1.0)

const stepsUnit = "steps/min"

proc makeSteps(
    st: Session, id: ActivityId
): PlotData {.nimcall, raises: [StoreError].} =
  ## The steps a minute of an activity on foot: twice the cadence its device records (one foot's strides a minute), its
  ## doublings undone.
  cadenceOf(st, id, true, 2.0)

template channelMaker(ch: ChannelKind): MakeActivityPlot =
  proc(st: Session, id: ActivityId): PlotData {.nimcall, raises: [StoreError].} =
    var points: seq[Point]
    let factor = shownAs(ch).factor
    for (t, v) in readChannel(st.db, id, ch):
      points.add (int64(t), v * factor)
    seriesOf(st, id, points)

proc alongPositions(st: Session, id: ActivityId): seq[Point] {.raises: [StoreError].} =
  ## The distance in metres along the activity's positions (after cleaning), at each of them, adding up within each
  ## stretch of riding and not across a break (a car, a GPS error): for an activity whose device gave no distance.
  var total = 0.0
  for piece in readTrack(st.db, id):
    for i, c in piece:
      if i > 0:
        total += haversine(piece[i - 1].lon, piece[i - 1].lat, c.lon, c.lat)
      result.add (int64(c.t), total)

proc makeDistance(
    st: Session, id: ActivityId
): PlotData {.nimcall, raises: [StoreError].} =
  ## The device's distance, else the distance along the positions (dev/plot-activity.md: the device's is preferred).
  let factor = shownAs(chDistance).factor
  var points: seq[Point]
  for (t, v) in readChannel(st.db, id, chDistance):
    points.add (int64(t), v * factor)
  if points.len == 0:
    for (t, v) in alongPositions(st, id):
      points.add (t, v * factor)
  seriesOf(st, id, points)

proc makers(): array[ChannelKind, MakeActivityPlot] =
  for ch in ChannelKind:
    # (each its own proc: a {.nimcall.} proc cannot hold the channel)
    result[ch] =
      case ch
      of chHeartRate:
        channelMaker(chHeartRate)
      of chCadence:
        makeCadence
      of chTemperature:
        channelMaker(chTemperature)
      of chPower:
        channelMaker(chPower)
      of chSpeed:
        channelMaker(chSpeed)
      of chDistance:
        makeDistance

const shownChannels = {chHeartRate} ## drawn unless told otherwise, with the altitude

const breakStyles = block:
  ## How each kind of break is drawn (the author, 2026-11-25): a GPS error a red line; carried orange and manual green,
  ## bands over time; a pause grey, darker the longer it is (barely seen at 0 s, darkest at five minutes), and only with one ride
  ## ticked: a pause may be noise, a light, or lunch (darkest at five minutes: the author), and with several rides whose it is could not be seen.
  var styles: seq[RuleStyle]
  for kind in BreakKind:
    styles.add(
      case kind
      of bkError:
        RuleStyle(series: $kind, colour: "#d62728")
      of bkCarried:
        RuleStyle(series: $kind, colour: "#ff7f0e", band: true)
      of bkManual:
        RuleStyle(series: $kind, colour: "#2ca02c", band: true)
      of bkPause:
        RuleStyle(
          series: $kind,
          colour: "#333333",
          band: true,
          fadeToS: some(300.0),
          alone: true,
        )
    )
  styles

proc makeBreaks(
    st: Session, id: ActivityId
): PlotData {.nimcall, raises: [StoreError].} =
  ## The breaks of the activity as rules: a series for each kind it has (drawn as `breakStyles` says), each point a
  ## break's start with its length in seconds.
  let (_, breaks) = readBreaks(st.db, id)
  for kind in BreakKind:
    var points: seq[Point]
    for b in breaks:
      if b.kind == kind:
        points.add (int64(b.startT), float(b.endT - b.startT))
    if points.len > 0:
      result.series.add Series(name: $kind, points: points)

func frameName*(ch: ChannelKind): string =
  ## What the user ticks or types: the channel's name as one word ("heartrate").
  specs[ch].name.replace("_", "")

proc contributions*(): seq[Contribution] =
  ## The subject, and its frames: the altitude, each channel, then the breaks.
  result.add contribute(subjectPoint, activitySubject)
  result.add contribute(
    plotFramePoint,
    PlotFrame(
      subject: activitySubject.name,
      name: "altitude",
      summary:
        "the altitude of the activity: the device's and the terrain's blended, and with one ride the two faint (none until the terrain is stored, at import or `nch climbs`)",
      shown: true,
      readsSelection: true,
      tables: @["activity", "ride_break", "terrain", "track"],
      unit: "m",
      mark: mkLine,
      lines: altitudeLines,
      axis: axActivity,
      makeActivity: makeAltitude,
    ),
  )
  let made = makers()
  for ch in ChannelKind:
    let s = specs[ch]
    let isDistance = ch == chDistance
    result.add contribute(
      plotFramePoint,
      PlotFrame(
        subject: activitySubject.name,
        name: frameName(ch),
        summary:
          "the " & s.title & " of the activity, as the device recorded it" & (
            if isDistance:
              " (else along its positions); can be the x axis, and is drawn with several rides only"
            elif ch == chCadence:
              " (not of a run or a walk: see steps)"
            else: ""
          ),
        shown: ch in shownChannels,
        readsSelection: true,
        tables:
          @["activity", "channel_series", "ride_break"] &
          (if isDistance: @["track"] else: @[]) &
          (if ch == chCadence: @["activity_tag"] else: @[]),
          # (whether it is a run: its sport)
        unit: shownAs(ch).unit,
        mark: mkLine,
        lines: (if ch == chCadence: zeroLines else: @[]),
        axis: axActivity,
        makeActivity: made[ch],
        along: isDistance,
        several: isDistance,
      ),
    )
    if ch == chCadence:
      result.add contribute(
        plotFramePoint,
        PlotFrame(
          subject: activitySubject.name,
          name: "steps",
          summary:
            "the steps a minute of a run or a walk: twice the cadence its device recorded, which counts one foot, with the device's doublings undone (what it recorded faint, with one ride)",
          shown: false,
          readsSelection: true,
          tables: @["activity", "channel_series", "ride_break", "activity_tag"],
          unit: stepsUnit,
          mark: mkLine,
          lines:
            zeroLines &
            @[LineStyle(series: deviceSeries, opacity: recordedOpacity, alone: true)],
          axis: axActivity,
          makeActivity: makeSteps,
        ),
      )
  result.add contribute(
    plotFramePoint,
    PlotFrame(
      subject: activitySubject.name,
      name: "breaks",
      summary:
        "the breaks of the activity across every panel: a GPS error a red line, carried orange, manual green, a pause grey and darker the longer (with one ride only)",
      shown: false,
      readsSelection: true,
      tables: @["activity", "ride_break"],
      unit: "s",
      mark: mkRule,
      styles: breakStyles,
      axis: axActivity,
      makeActivity: makeBreaks,
    ),
  )

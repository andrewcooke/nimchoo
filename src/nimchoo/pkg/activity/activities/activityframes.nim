## The inside of an activity, as a subject (`activity`, beside `activities`): its readings (heart rate, speed, ...) over its
## own time, offered to `plot/frames` on the axis of one activity (other packages add theirs to the subject: `altitude`
## the altitude).  The things to show are the selected activities, one by one (`subject.pickActivities`, in the
## selection's order): the page ticks the first, and overlays those ticked, each from its start.  The subject's gaps
## (`timeGaps`) are the ride's breaks of the kinds over time (`timeBreaks`: manual, carried, pause, as the import stored
## them in `ride_break`), where the plot breaks every line, whoever drew it, so that a pause is a gap; not at a blink
## (noise) nor at a GPS error (nothing is missing in time).  A frame is made for each reading of `Recorded` (`readings`), so a reading added there is
## drawn here with no more code; each is drawn as believed (`readings/believed`: a heart rate stuck or a spike left out,
## as every figure leaves it out).  The speed is drawn in kmh and the distance in km (`shownAs`); the distance is the
## device's, else the distance along the positions, and can be the x axis (`along`): the device's distance does not
## advance while the timer is off, so on that axis every break is a gap of no width.  The cadence of an activity on foot
## (a run, a walk) is drawn as steps a minute (`steps`, twice what the device records: the FIT standard counts one foot's
## strides), with the device's doublings undone (`readings/believed`), so the cadence frame holds every other sport, in rpm,
## and each axis has one unit.  The breaks themselves are a frame of
## rules (`breaks`, `breakStyles`): a GPS error a red line; carried and manual bands, orange and green; a pause a grey
## band darker the longer it is, with one ride ticked only.

import std/[math, options, strutils, times]
import ../../../core/[errors, extension, ids, markup]
import ../../library/geo/geo
import ../../library/readings/[believed, readings]
import ../../library/ride/[sport, stretch]
import ../../library/time/time
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/riding
import ../../spine/selection/selection
import ../../spine/series/stored
import ../../spine/user/session
import ../../registry/subject/subjects
import ../tags/sport
import ../../view/plot/frames
import ./subject

{.push raises: [].}

proc selected(st: Session): int {.raises: [StoreError].} =
  selectedCount(st)

proc timeGaps(st: Session, id: int64): seq[TimeGap] {.nimcall, raises: [StoreError].} =
  ## The breaks of the activity over time (`timeBreaks`): a line breaks at a pause, not at a blink (noise) nor at a GPS
  ## error (nothing is missing in time).
  for b in readBreaks(st.db, ActivityId(id)).breaks:
    if b.kind in timeBreaks:
      result.add (int64(b.startT), int64(b.endT))

const activitySubject = Subject(
  name: "activity",
  summary: ~"the inside of each selected activity, over its own time (tick them on the page; see `nch activities --select`)",
  selected: selected,
  emptyHint: ~"see `nch activities --select`",
  pick: some[PickList](pickActivities),
  gaps: some[GapList](timeGaps),
)

func plotData(named: openArray[(string, seq[Point])]): PlotData =
  ## Each series that has points.
  for (name, points) in named:
    if points.len > 0:
      result.series.add Series(name: name, points: points)

func plotData(points: seq[Point]): PlotData =
  plotData([("default", points)])

type Recorded* = range[rdHeartRate .. rdDistance]
  ## the readings drawn as the device recorded them (the altitude is drawn blended, by `altitude`)

func shownAs*(ch: Recorded): tuple[unit: string, factor: float] =
  ## How a reading is drawn: the unit, and what its value (in the reading's own unit) is multiplied by to give it.
  case ch
  of rdSpeed:
    ("kmh", 3.6)
  of rdDistance:
    ("km", 0.001)
  of rdHeartRate, rdCadence, rdTemperature, rdPower:
    (ch.unit, 1.0)

proc isOnFoot(st: Session, id: ActivityId): bool {.raises: [StoreError].} =
  ## Whether the activity is on foot (its sport: `tags/sport`).
  let text = st.db.scalar(string, "select " & sportSql(":id"), id = id)
  parseSport(sportParts(text).sport) in onFoot

const
  zeroSeries = "zero"
    ## the readings of a cadence that are 0 (coasting, standing): drawn lighter
  zeroLines = @[LineStyle(series: zeroSeries, opacity: 0.3, alone: false)]
    ## (zeros left out would hide coasting; drawn in full they are busy)

proc cadenceOf(
    st: Session, id: ActivityId, onFoot: bool, factor: float
): PlotData {.raises: [StoreError].} =
  ## The cadence, times `factor`, if the activity is on foot (`onFoot`) or is not (not `onFoot`); else nothing.  On foot
  ## the device's doublings are undone (`readings/believed`), and what it recorded is a faint line beside.
  if isOnFoot(st, id) != onFoot:
    return
  # (each a line of its own, broken where the other has its readings, so that one stretch of zeros is not joined to the
  # next)
  func breakOff(line: var seq[Point], t: int64) =
    if line.len > 0 and not line[^1][1].isNaN:
      line.add (t, NaN)

  let recorded = readSeries(st.db, id, rdCadence)
  let shown = believed(rdCadence, recorded, onFoot)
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
  plotData([("default", moving), (zeroSeries, still), (deviceSeries, device)])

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

template readingMaker(ch: Recorded): MakeActivityPlot =
  proc(st: Session, id: ActivityId): PlotData {.nimcall, raises: [StoreError].} =
    var points: seq[Point]
    let factor = shownAs(ch).factor
    for (t, v) in believed(ch, readSeries(st.db, id, ch)):
      points.add (int64(t), v * factor)
    plotData(points)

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
  ## The device's distance, else the distance along the positions.
  let factor = shownAs(rdDistance).factor
  var points: seq[Point]
  for (t, v) in readSeries(st.db, id, rdDistance):
    points.add (int64(t), v * factor)
  if points.len == 0:
    for (t, v) in alongPositions(st, id):
      points.add (t, v * factor)
  plotData(points)

proc makers(): array[Recorded, MakeActivityPlot] =
  for ch in Recorded:
    # (each its own proc: a {.nimcall.} proc cannot hold the reading)
    result[ch] =
      case ch
      of rdHeartRate:
        readingMaker(rdHeartRate)
      of rdCadence:
        makeCadence
      of rdTemperature:
        readingMaker(rdTemperature)
      of rdPower:
        readingMaker(rdPower)
      of rdSpeed:
        readingMaker(rdSpeed)
      of rdDistance:
        makeDistance

const shownChannels = {rdHeartRate} ## drawn unless told otherwise, with the altitude

const breakStyles = block:
  ## How each kind of break is drawn: a GPS error a red line; carried orange and manual green,
  ## bands over time; a pause grey, darker the longer it is (barely seen at 0 s, darkest at five minutes), and only with one ride
  ## ticked: a pause may be noise, a light, or lunch, and with several rides whose it is could not be seen.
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

func frameName*(ch: Recorded): string =
  ## What the user ticks or types: the reading's name as one word ("heartrate").
  ch.name.replace("_", "")

proc contributions*(): seq[Contribution] =
  ## The subject, and its frames: each reading the device recorded, then the breaks.
  result.add contribute(subjectPoint, activitySubject)
  let made = makers()
  for ch in Recorded:
    let isDistance = ch == rdDistance
    result.add contribute(
      plotFramePoint,
      PlotFrame(
        subject: activitySubject.name,
        name: frameName(ch),
        summary:
          ~"the {ch.title} of the activity, as the device recorded it, a sensor's faults left out" &
          (
            if isDistance:
              ~" (else along its positions); can be the x axis, and is drawn with several rides only"
            elif ch == rdCadence:
              ~" (not of a run or a walk: see steps)"
            else:
              ~""
          ),
        shown: ch in shownChannels,
        readsSelection: true,
        tables:
          @["activity", "series"] & (if ch == rdCadence: @["activity_tag"]
          else: @[]) & (
            # (whether it is a run: its sport)
            if isDistance: @["ride_break"] else: @[]
          ), # (along the positions, by stretch)
        unit: shownAs(ch).unit,
        mark: mkLine,
        lines: (if ch == rdCadence: zeroLines else: @[]),
        axis: axActivity,
        makeActivity: made[ch],
        along: isDistance,
        several: isDistance,
      ),
    )
    if ch == rdCadence:
      result.add contribute(
        plotFramePoint,
        PlotFrame(
          subject: activitySubject.name,
          name: "steps",
          summary: ~"the steps a minute of a run or a walk: twice the cadence its device recorded, which counts one foot, with the device's doublings undone (what it recorded faint, with one ride)",
          shown: false,
          readsSelection: true,
          tables: @["activity", "activity_tag", "series"],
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
      summary: ~"the breaks of the activity across every panel: a GPS error a red line, carried orange, manual green, a pause grey and darker the longer (with one ride only)",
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

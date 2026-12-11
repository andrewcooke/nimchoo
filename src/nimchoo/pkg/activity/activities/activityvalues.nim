## The activity's own figures, as values of the subject `activities` (`subject/values`): its distance, its active time and
## its elapsed time, read from the importer's columns of the activity (`a`); its average speed while active; and its
## greatest speed, the best average over `speedWindowS` of the speed readings (one reading, a spike or the jitter of a
## GPS, would decide the highest) without their spikes (`spikeKmh` above the median of those near them: a sensor's fault;
## one far below is a stop, which is real), worked out from them by the SQL function `max_speed_kmh(activity_id)` (`db/functions`:
## remembered while the connection is open, not stored).  Each gives a range option, a key of `--sort`, a column and a
## total of `nch activities`, as a value from any other package does.

import std/options
import ../../../core/[errors, extension, ids, markup]
import ../../library/readings/[medians, readings]
import ../../library/time/time
import ../../resource/db/[functions, sqltext, statement]
import ../../spine/importer/active
import ../../spine/series/stored as series
import ../../registry/subject/values

const
  speedWindowS* = 10 ## the greatest speed is the best average over this many seconds
  speedGapS* = 30
    ## a window with a gap in the readings longer than this is not counted (a reading holds until the next: some
    ## devices record one every 8 to 12 seconds)
  spikeHalfS = 15
    ## a reading is compared with the median of those this near it, either side
  spikeKmh* = 40.0
    ## further above that median than this is a spike (71 readings of the author's 6.3 million are this far from it either
    ## way, and those above it 100, 97, 77, 68 and 67 kmh)

{.push raises: [].}

func distanceValue*(): Value =
  ## The distance: the device's, else along the positions.
  Value(
    subject: "activities",
    name: "distance",
    quantity: quDistance,
    descending: true,
    help: ~"distance",
    first: ~"the longest first",
    total: toSum,
    shown: true,
    strayBelow: some(50.0), # (shows as 0.0)
    sql: sqlOf("a.distance_m"),
  )

func activeValue*(): Value =
  ## The riding less its breaks (`importer/active.nim`; as Strava's moving time).
  Value(
    subject: "activities",
    name: "active",
    quantity: quDuration,
    descending: true,
    help: ~"active time (the riding, less the stops and anything carried)",
    first: ~"the most active time first",
    total: toSum,
    shown: true,
    strayBelow: some(30.0),
    sql: sqlOf(activeSql()),
  )

func elapsedValue(): Value =
  ## The time from the start to the end.
  Value(
    subject: "activities",
    name: "elapsed",
    quantity: quDuration,
    descending: true,
    help: ~"elapsed time (from start to end)",
    first: ~"the most time from start to end first",
    total: toSum,
    shown: false,
    sql: sqlOf("(a.end_epoch - a.start_epoch)"),
  )

func bestAverage*(
    readings: openArray[(UnixTime, float)], windowS, gapS: int
): Option[float] =
  ## The best average over `windowS` seconds of readings taken as steps (each holds until the next), over the windows
  ## with no gap longer than `gapS`; none if no window fits.
  var best = none(float)
  var lo = 0 # the first reading of the window
  var area = 0.0 # of the steps from `lo` to `hi`
  var hi = 0
  for k in 1 ..< readings.len:
    let dt = int64(readings[k][0]) - int64(readings[k - 1][0])
    if dt <= 0 or dt > gapS:
      lo = k
      hi = k
      area = 0
      continue
    area += readings[k - 1][1] * float(dt)
    hi = k
    while int64(readings[hi][0]) - int64(readings[lo + 1][0]) >= windowS:
      let step = int64(readings[lo + 1][0]) - int64(readings[lo][0])
      area -= readings[lo][1] * float(step)
      inc lo
    let span = int64(readings[hi][0]) - int64(readings[lo][0])
    if span >= windowS:
      let average = area / float(span)
      if best.isNone or average > best.get:
        best = some(average)
  best

func withoutSpikes*(readings: openArray[(UnixTime, float)]): seq[(UnixTime, float)] =
  ## The speed readings (m/s) without those more than `spikeKmh` above the median of those near them.
  var times: seq[int64]
  var values: seq[float]
  for (t, v) in readings:
    times.add int64(t)
    values.add v
  let near = medians(times, values, spikeHalfS)
  for k, r in readings:
    if (values[k] - near[k]) * 3.6 <= spikeKmh:
      result.add r

proc maxSpeedFigure(
    db: DbConn, id: int64
): Option[float] {.nimcall, raises: [StoreError].} =
  let best = bestAverage(
    withoutSpikes(readSeries(db, ActivityId(id), rdSpeed)), speedWindowS, speedGapS
  )
  if best.isSome:
    some(best.get * 3.6)
  else:
    none(float)

func speedValue(): Value =
  ## The distance over the active time.
  Value(
    subject: "activities",
    name: "speed",
    quantity: quSpeed,
    descending: true,
    help: ~"average speed while active",
    first: ~"the fastest first",
    total: toNone,
    shown: false,
    sql: sqlOf("(a.distance_m / nullif(" & activeSql() & ", 0) * 3.6)"),
  )

func maxSpeedValue(): Value =
  Value(
    subject: "activities",
    name: "max-speed",
    quantity: quSpeed,
    descending: true,
    help: ~"greatest speed: the best average over {speedWindowS} seconds",
    first: ~"the fastest first",
    total: toMax,
    shown: false,
    sql: sqlOf("max_speed_kmh(a.id)"),
  )

proc contributions*(): seq[Contribution] =
  ## The activity's own values, and the function the greatest speed needs.
  @[
    contribute(
      sqlFunctionPoint, SqlFunction(name: "max_speed_kmh", figure: maxSpeedFigure)
    ),
    contribute(valuePoint, distanceValue()),
    contribute(valuePoint, activeValue()),
    contribute(valuePoint, elapsedValue()),
    contribute(valuePoint, speedValue()),
    contribute(valuePoint, maxSpeedValue()),
  ]

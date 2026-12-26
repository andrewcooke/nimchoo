## The readings as believed: what every figure and every view takes a reading to be, its sensor's faults left out.  The
## readings stored are never changed; each rule is applied when they are read, the same for a value, a section of the
## summary and a plot, so that a plot shows what the figures count.  Pure.
##
## **Heart rate**: a stretch that does not change (`flatRangeBpm` over `flatWindowS`: a strap stuck at 242 bpm for three
## hours), then a reading more than `heartSpikeBpm` from the median of those within `heartSpikeHalfS` (of those left).
##
## **Speed**: a reading more than `speedSpikeKmh` above the median of those within `speedSpikeHalfS` (one far below is a
## stop, which is real).
##
## **Cadence**: the device's doublings undone.  A watch that counts steps at the wrist sometimes records twice the
## cadence: in bursts of a few seconds, and on a slow steep climb flipping back and forth (the author's walk of
## 2024-04-07: 55 to 57 strides a minute with bursts of 112 to 118; on climbs about 40 and about 79 in turn).  Each
## reading is compared with a baseline, the `baselineQuantile` of the `reachN` readings either side that are not zero
## and not taken as doubled (by count, however far away: after a stop the baseline is the level from before it; by time,
## just after a stop the few readings near were often doubled, and were the baseline): a low quantile, because on a
## climb nearly half the readings may be doubled, and the median is pulled up by them.  A reading within `tolerance` of
## twice the baseline is taken as doubled, and halved.  The baseline is then made again without those, until nothing
## changes: the first pass finds most, the later ones those the first baseline hid (never made from halved readings,
## which would pull it down at each pass: on a bike's it then halved steady readings).  On the walk (measured
## 2026-11-30): 428 readings halved; 42 left at 70 or more strides a minute, against 71 with a baseline of 30 s either
## side by time (20 and 12 of them between 1:35 and 2:05, where the walk keeps stopping); those left are the watch
## settling after a stop (60, then 71 to 73, then 40 to 44: about 1.5 to 1.75 times, not twice), which is not a doubling
## and is left.  The median as the baseline left 98 at 75 or more where the 25th percentile left 32.  A reading beside
## one taken as doubled, and near it, is doubled too, so that a long doubled stretch is corrected as a whole (in its
## middle even the low quantile is a doubled reading).  Zeros (standing, coasting) are left as they are.  For activities
## on foot only: a pedal sensor does not double, and on the author's rides the rule halved 0.5 % of steady readings
## (where pulling away makes the baseline half the cadence).

import std/[algorithm, deques, math, sequtils]
import ../time/time
import ./[medians, readings]

{.push raises: [].}

const
  flatWindowS* = 1800
  flatRangeBpm* = 5.0
    ## readings that stay within this for `flatWindowS` are not a heart (a strap that read 242 to 245 bpm for three
    ## hours): of the author's 1,006 rides with a heart rate, that one ranges 2 bpm over 30 minutes, and the steadiest
    ## real one 9 (measured 2026-12-09)
  heartSpikeHalfS = 15
    ## a reading is compared with the median of those this near it, either side
  heartSpikeBpm = 30.0
    ## further than this from that median is a spike (112 readings of the author's 6.16 million, 2026-12-09)
  speedSpikeHalfS = 15
    ## a speed is compared with the median of those this near it, either side
  speedSpikeKmh* = 40.0
    ## further above that median than this is a spike (71 readings of the author's 6.3 million are this far from it
    ## either way, and those above it 100, 97, 77, 68 and 67 kmh)

type BelievedHeart* = object
  ## the heart rate that counts, and what was ignored as a fault of the sensor
  kept*: seq[(UnixTime, int)]
  flat*: int ## readings that did not change (`flatRangeBpm`)
  spikes*: int ## readings far from those around them (`heartSpikeBpm`)

func flatReadings(readings: openArray[(UnixTime, int)]): seq[bool] =
  ## Which readings lie in a window of `flatWindowS` that is covered (at least one reading every two seconds, over nine
  ## tenths of it) and stays within `flatRangeBpm`.
  result = newSeq[bool](readings.len)
  var hi = 0 # the window is readings[lo ..< hi]
  var maxes, mins: Deque[int]
    # (indices whose values fall, and rise: the window's highest and lowest at the front)
  var marked = 0 # readings before this are marked already
  for lo in 0 ..< readings.len:
    while hi < readings.len and
        int64(readings[hi][0]) - int64(readings[lo][0]) < flatWindowS:
      while maxes.len > 0 and readings[maxes.peekLast][1] <= readings[hi][1]:
        maxes.popLast
      maxes.addLast hi
      while mins.len > 0 and readings[mins.peekLast][1] >= readings[hi][1]:
        mins.popLast
      mins.addLast hi
      inc hi
    while maxes.peekFirst < lo:
      maxes.popFirst
    while mins.peekFirst < lo:
      mins.popFirst
    let covered =
      hi - lo >= flatWindowS div 2 and
      float(int64(readings[hi - 1][0]) - int64(readings[lo][0])) >=
      0.9 * float(flatWindowS)
    if covered and
        float(readings[maxes.peekFirst][1] - readings[mins.peekFirst][1]) <= flatRangeBpm:
      for k in max(lo, marked) ..< hi:
        result[k] = true
      marked = hi

func believedHeart*(readings: openArray[(UnixTime, int)]): BelievedHeart =
  ## The heart rate without the faults of the sensor, which leave gaps (`ff` counts a gap as nothing): a stretch that
  ## does not change, then a reading far from the median of those near it (of the readings left).
  let flat = flatReadings(readings)
  var rest: seq[(UnixTime, int)]
  for k, r in readings:
    if flat[k]:
      inc result.flat
    else:
      rest.add r
  var times: seq[int64]
  var values: seq[float]
  for r in rest:
    times.add int64(r[0])
    values.add float(r[1])
  let near = medians(times, values, heartSpikeHalfS)
  for k, r in rest:
    if abs(values[k] - near[k]) > heartSpikeBpm:
      inc result.spikes
    else:
      result.kept.add r

func believedSpeed(readings: openArray[(UnixTime, float)]): seq[(UnixTime, float)] =
  ## The speed readings (m/s) without those more than `speedSpikeKmh` above the median of those near them (one far below
  ## is a stop, which is real).
  var times: seq[int64]
  var values: seq[float]
  for (t, v) in readings:
    times.add int64(t)
    values.add v
  let near = medians(times, values, speedSpikeHalfS)
  for k, r in readings:
    if (values[k] - near[k]) * 3.6 <= speedSpikeKmh:
      result.add r

const
  reachN = 30
    ## the baseline is made of this many readings either side (those not zero and not taken as doubled), however far
    ## away
  baselineQuantile = 0.25
  tolerance = 0.15
    ## how near twice the baseline a reading must be to be taken as doubled, as a share of the baseline
  mostPasses = 10

func undoubled(readings: openArray[(UnixTime, float)]): seq[(UnixTime, float)] =
  ## The readings, in time order, with those the device doubled halved.
  var doubled = newSeq[bool](readings.len)
  for _ in 1 .. mostPasses:
    var next = doubled
    for i, (t, v) in readings:
      if v <= 0:
        continue
      # (the baseline from the readings not taken as doubled, as recorded: never from halved ones, which would pull it
      # down at each pass until steady readings were halved too, as happened on a bike's.  The nearest by count, not by
      # time, so that after a stop it is the level from before the stop: by time, just after one, the few readings near
      # were often doubled, and were the baseline)
      var near: seq[float]
      for step in [-1, 1]:
        var j = i + step
        var found = 0
        while j >= 0 and j < readings.len and found < reachN:
          if readings[j][1] > 0 and not doubled[j]:
            near.add readings[j][1]
            inc found
          j += step
      if near.len == 0:
        continue
      near.sort()
      let base = near[int(baselineQuantile * float(near.high))]
      next[i] = abs(v / 2 - base) <= tolerance * base
    # a stretch is doubled as a whole: a reading beside one taken as doubled, and near it, is doubled too (in the middle
    # of a long stretch even the low quantile is a doubled reading, so the baseline finds only its ends)
    for k in 0 ..< 2:
      let order =
        if k == 0:
          toSeq(1 ..< readings.len)
        else:
          toSeq(countdown(readings.high - 1, 0))
      for i in order:
        let n =
          if k == 0:
            i - 1
          else:
            i + 1
        let (v, w) = (readings[i][1], readings[n][1])
        if not next[i] and next[n] and v > 0 and abs(v - w) <= tolerance * w:
          next[i] = true
    if next == doubled:
      break
    doubled = next
  for i, (t, v) in readings:
    result.add (
      t,
      if doubled[i]:
        v / 2
      else:
        v,
    )

func believed*(
    reading: ScalarReading, readings: openArray[(UnixTime, float)], onFoot = false
): seq[(UnixTime, float)] =
  ## The readings of one kind (in its unit, in time order) as believed: the heart rate (`believedHeart`, whole bpm), the
  ## speed (`believedSpeed`), the cadence of an activity on foot (`undoubled`; `onFoot` matters to nothing else); the
  ## others as recorded (the altitude is blended with the terrain's by `altitude`).
  case reading
  of rdHeartRate:
    var bpm: seq[(UnixTime, int)]
    for (t, v) in readings:
      bpm.add (t, int(round(v)))
    for (t, v) in believedHeart(bpm).kept:
      result.add (t, float(v))
  of rdSpeed:
    result = believedSpeed(readings)
  of rdCadence:
    result = (if onFoot: undoubled(readings) else: @readings)
  of rdTemperature, rdPower, rdDistance, rdAltitude:
    result = @readings

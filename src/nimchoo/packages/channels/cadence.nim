## A cadence with the device's doublings undone.  A watch that counts steps at the wrist sometimes records twice the cadence:
## in bursts of a few seconds, and on a slow steep climb flipping back and forth (the author's walk of 2024-04-07: 55 to 57
## strides a minute with bursts of 112 to 118; on climbs about 40 and about 79 in turn).  The readings are kept as the device
## recorded them; this is applied when they are read for display (as a ride's altitude is: altitude/blend.nim).
##
## Each reading is compared with a baseline, the `baselineQuantile` of the readings within `reachS` either side (by time,
## the zeros left out): a low quantile, because on a climb nearly half the readings may be doubled, and the median is pulled
## up by them.  A reading within `tolerance` of twice the baseline is halved.  The baseline is then made again from the
## readings as corrected, until nothing changes: the first pass finds most of them, the later ones those the first
## baseline hid.  On the walk: 387 readings halved in four passes (302, 39, 29, 17), the mean jump between readings from
## 0.75 to 0.51, against 248 halved and 98 left at 75 or more with the median as the baseline (measured 2026-11-30).
## A reading beside one taken as doubled, and near it, is doubled too, so that a long doubled stretch is corrected as a whole
## (in its middle even the low quantile is a doubled reading).  Zeros (standing, coasting) are left as they are.  For
## activities on foot only: a pedal sensor does not double, and on the author's rides the rule halved 0.5 % of steady
## readings (where pulling away makes the baseline half the cadence).  Pure.

import std/[algorithm, sequtils]
import ../fit/time

{.push raises: [].}

const
  reachS = 30 ## the baseline looks this many seconds either side
  baselineQuantile = 0.25
  tolerance = 0.15
    ## how near twice the baseline a reading must be to be taken as doubled, as a share of the baseline
  mostPasses = 10

func undoubled*(readings: openArray[(UnixTime, float)]): seq[(UnixTime, float)] =
  ## The readings, in time order, with those the device doubled halved.
  var doubled = newSeq[bool](readings.len)
  for _ in 1 .. mostPasses:
    var next = doubled
    var lo, hi = 0 # the readings within reach of the one looked at: lo ..< hi
    for i, (t, v) in readings:
      while lo < readings.len and int64(readings[lo][0]) < int64(t) - reachS:
        inc lo
      while hi < readings.len and int64(readings[hi][0]) <= int64(t) + reachS:
        inc hi
      if v <= 0:
        continue
      # (the baseline from the readings not taken as doubled, as recorded: never from halved ones, which would pull it
      # down at each pass until steady readings were halved too, as happened on a bike's)
      var near: seq[float]
      for j in lo ..< hi:
        if readings[j][1] > 0 and not doubled[j]:
          near.add readings[j][1]
      if near.len == 0:
        continue
      near.sort()
      let base = near[int(baselineQuantile * float(near.high))]
      next[i] = abs(v / 2 - base) <= tolerance * base
    # a stretch is doubled as a whole: a reading beside one taken as doubled, and near it, is doubled too (in the middle of
    # a long stretch even the low quantile is a doubled reading, so the baseline finds only its ends)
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

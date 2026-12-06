## A cadence with the device's doublings undone.  A watch that counts steps at the wrist sometimes records twice the cadence:
## in bursts of a few seconds, and on a slow steep climb flipping back and forth (the author's walk of 2024-04-07: 55 to 57
## strides a minute with bursts of 112 to 118; on climbs about 40 and about 79 in turn).  The readings are kept as the device
## recorded them; this is applied when they are read for display (as a ride's altitude is: altitude/blend.nim).
##
## Each reading is compared with a baseline, the `baselineQuantile` of the `reachN` readings either side that are not zero
## and not taken as doubled (by count, however far away: after a stop the baseline is the level from before it; by time,
## just after a stop the few readings near were often doubled, and were the baseline): a low quantile, because on a climb
## nearly half the readings may be doubled, and the median is pulled up by them.  A reading within `tolerance` of twice the
## baseline is taken as doubled, and halved.  The baseline is then made again without those, until nothing changes: the
## first pass finds most, the later ones those the first baseline hid (never made from halved readings, which would pull it
## down at each pass: on a bike's it then halved steady readings).  On the walk (measured 2026-11-30): 428 readings halved;
## 42 left at 70 or more strides a minute, against 71 with a baseline of 30 s either side by time (20 and 12 of them
## between 1:35 and 2:05, where the walk keeps stopping); those left are the watch settling after a stop (60, then 71 to
## 73, then 40 to 44: about 1.5 to 1.75 times, not twice), which is not a doubling and is left.  The median as the baseline
## left 98 at 75 or more where the 25th percentile left 32.
## A reading beside one taken as doubled, and near it, is doubled too, so that a long doubled stretch is corrected as a whole
## (in its middle even the low quantile is a doubled reading).  Zeros (standing, coasting) are left as they are.  For
## activities on foot only: a pedal sensor does not double, and on the author's rides the rule halved 0.5 % of steady
## readings (where pulling away makes the baseline half the cadence).  Pure.

import std/[algorithm, sequtils]
import ../../library/time/time

{.push raises: [].}

const
  reachN = 30
    ## the baseline is made of this many readings either side (those not zero and not taken as doubled), however far away
  baselineQuantile = 0.25
  tolerance = 0.15
    ## how near twice the baseline a reading must be to be taken as doubled, as a share of the baseline
  mostPasses = 10

func undoubled*(readings: openArray[(UnixTime, float)]): seq[(UnixTime, float)] =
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

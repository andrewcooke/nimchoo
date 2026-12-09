## The training impulse of an activity's heart rate, by stretch of riding.  Pure.
##
## From the readings (time, beats per minute) of an activity: the heart-rate zone at each
## reading, a number from 1 to 6 (from the user's threshold heart rate and zone edges); the zone
## between two readings is a straight line in time; the impulse of an instant is
## `((zone - zero) / (one - zero)) ^ gamma`, clipped at 0; and the impulse of a stretch of riding
## (the importer's `readStretches`) is the integral of that over the time the readings cover, kept as one
## lump at its centre (the time weighted by the impulse).  Fitness and fatigue are then exact sums
## of decaying lumps: measured against an impulse worked out by the minute, the largest difference
## in a day-end's fatigue over the author's history is 0.1 (dev/ff.md).  Two readings further apart
## than `max_gap_s` cover nothing.  The unit is the Python original's: the impulse "per 10 seconds"
## (a zone-6 effort for 10 seconds is 1).  The original works on a 10-second grid for the sake of
## pandas; this integrates exactly, so an irregular recording interval has no effect.

import std/[algorithm, deques, math, options]
import ../../../core/ids
import ../../library/time/time
import ../../spine/user/zones
import ../tags/tag

{.push raises: [].}

const unitSeconds* = 10.0 ## the impulse is "per 10 seconds"

const
  flatWindowS* = 1800
  flatRangeBpm* = 5.0
    ## readings that stay within this for `flatWindowS` are not a heart (a strap that read 242 to 245 bpm for three hours):
    ## of the author's 1,006 rides with a heart rate, that one ranges 2 bpm over 30 minutes, and the steadiest real one 9
    ## (measured 2026-12-09)
  spikeWindowS* = 15
    ## a reading is compared with the median of those this near it, either side
  spikeBpm* = 30.0
    ## further than this from that median is a spike (112 readings of the author's 6.16 million, 2026-12-09)

type
  Model* = object
    id*: ModelId
    name*: string
    gamma*, zero*, one*: float
    maxGapS*: int
    fitnessDecayD*, fatigueDecayD*: float
    fitnessScale*, fatigueScale*: float
      ## the weights of the curves in form: `fitnessScale * fitness - fatigueScale * fatigue`
    patterns*: seq[TagPattern]
      ## the activities that count: those with a tag matching every one (none: all of them)
    builtIn*: bool ## made by the program: selected for every user from the start

  Stretch* = tuple[startT, endT: int64]
    ## a stretch of riding: its first and last second (Unix seconds, plain: arithmetic)

  Lump* = tuple[t: int64, value: float]
    ## an impulse counted at one instant (Unix seconds)

func defaultModel*(): Model =
  ## The values the original uses.
  Model(
    name: "default",
    gamma: 2,
    zero: 1,
    one: 6,
    maxGapS: 60,
    fitnessDecayD: 42,
    fatigueDecayD: 7,
    fitnessScale: 1,
    fatigueScale: 5,
    builtIn: true,
  )

func sameImpulse*(a, b: Model): bool =
  ## Whether the two give the same impulses (the decays, the scales and the patterns do not change them).
  a.gamma == b.gamma and a.zero == b.zero and a.one == b.one and a.maxGapS == b.maxGapS

func problem*(m: Model): Option[string] =
  ## Why a model cannot be used (none if it can).
  if not (m.gamma > 0):
    return some("gamma must be above 0")
  if not (m.zero < m.one):
    return some("zero must be less than one")
  if m.maxGapS < 1:
    return some("max-gap must be at least 1 second")
  if not (m.fitnessDecayD > 0 and m.fatigueDecayD > 0):
    return some("the decay times must be above 0")
  if not (m.fitnessScale > 0 and m.fatigueScale > 0):
    return some("the scales must be above 0")

func zoneOf*(bpm: float, h: Heart): float =
  ## The heart-rate zone, from 1 to 6: 1 up to the first edge, then rising from one whole number
  ## to the next across each band, and 6 above the last edge.
  var lower = 0.0
  for i in 0 .. 4:
    let upper = h.zones[i] * float(h.fthr) / 100
    if bpm <= upper:
      return
        if i == 0:
          1.0
        else:
          float(i + 1) + (bpm - lower) / (upper - lower)
    lower = upper
  6.0

func bandOf*(bpm: float, h: Heart): int =
  ## The heart-rate zone a reading is in, a whole number from 1 to 6: 1 up to the first edge, 6 above the last.
  for i in 0 .. 4:
    if bpm <= h.zones[i] * float(h.fthr) / 100:
      return i + 1
  6

type InZones* = object ## the time a ride's heart rate spent in each zone
  seconds*: array[1 .. 6, float]
  average*: float ## the heart rate, over that time
  highest*: int

iterator pieces(
    readings: openArray[(UnixTime, int)], maxGapS: int
): tuple[seconds: float, bpm, next: int] =
  ## Each piece between two readings that counts: its length, the heart rate at its start (which holds over it) and at
  ## its end.  A piece longer than `maxGapS` is a gap in the heart rate, and counts for nothing (as in the impulse).
  for i in 1 ..< readings.len:
    let dt = float(int64(readings[i][0]) - int64(readings[i - 1][0]))
    if dt > 0 and dt <= float(maxGapS):
      yield (dt, readings[i - 1][1], readings[i][1])

func heartFigures*(
    readings: openArray[(UnixTime, int)], maxGapS: int
): Option[tuple[average: float, highest: int]] =
  ## The average heart rate over the pieces that count (`pieces`), and the highest of their readings; none if none
  ## counts.
  var total, weighted = 0.0
  var highest = 0
  for (dt, bpm, next) in pieces(readings, maxGapS):
    total += dt
    weighted += dt * float(bpm)
    highest = max(highest, max(bpm, next))
  if total > 0:
    some((weighted / total, highest))
  else:
    none(tuple[average: float, highest: int])

func inZones*(readings: openArray[(UnixTime, int)], h: Heart, maxGapS: int): InZones =
  ## The seconds spent in each zone: each piece that counts (`pieces`) in the zone of its start.
  for (dt, bpm, _) in pieces(readings, maxGapS):
    result.seconds[bandOf(float(bpm), h)] += dt
  let figures = heartFigures(readings, maxGapS)
  if figures.isSome:
    (result.average, result.highest) = figures.get

func level*(zone: float, m: Model): float =
  ## Where a zone lies between `zero` (0) and `one` (1); below zero it is negative.
  (zone - m.zero) / (m.one - m.zero)

func powIntegral*(u0, u1, dt, g: float): float =
  ## The integral over `dt` of `max(u, 0) ^ g`, where u runs in a straight line from u0 to u1.
  if dt <= 0 or (u0 <= 0 and u1 <= 0):
    return 0
  var a = u0
  var b = u1
  var length = dt
  if a < 0: # (then b > 0) only the part after it crosses 0
    length = dt * b / (b - a)
    a = 0
  elif b < 0:
    length = dt * a / (a - b)
    b = 0
  if abs(b - a) <= 1e-9 * max(a, b):
    return length * pow((a + b) / 2, g)
  length * (pow(b, g + 1) - pow(a, g + 1)) / ((g + 1) * (b - a))

type Cleaned* = object
  ## the heart rate that counts, and what was ignored as a fault of the sensor
  kept*: seq[(UnixTime, int)]
  flat*: int ## readings that did not change (`flatRangeBpm`)
  spikes*: int ## readings far from those around them (`spikeBpm`)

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

func cleaned*(readings: openArray[(UnixTime, int)]): Cleaned =
  ## The heart rate without the faults of the sensor, which leave gaps (that count for nothing if longer than a model's
  ## `maxGapS`, as any gap): a stretch that does not change, then a reading far from the median of those near it (of
  ## the readings left).  The heart rate stored is never changed.
  let flat = flatReadings(readings)
  var rest: seq[(UnixTime, int)]
  for k, r in readings:
    if flat[k]:
      inc result.flat
    else:
      rest.add r
  var lo, hi = 0
  for r in rest:
    let t = int64(r[0])
    while int64(rest[lo][0]) < t - spikeWindowS:
      inc lo
    while hi < rest.len and int64(rest[hi][0]) <= t + spikeWindowS:
      inc hi
    var near = newSeq[int](hi - lo)
    for k in lo ..< hi:
      near[k - lo] = rest[k][1]
    near.sort()
    let median =
      if near.len mod 2 == 1:
        float(near[near.len div 2])
      else:
        0.5 * float(near[near.len div 2 - 1] + near[near.len div 2])
    if abs(float(r[1]) - median) > spikeBpm:
      inc result.spikes
    else:
      result.kept.add r

func stretchImpulse*(
    readings: openArray[(UnixTime, int)],
    stretches: openArray[Stretch],
    h: Heart,
    m: Model,
): seq[Lump] =
  ## The impulse of each stretch (in time order), at its centre: one lump a stretch, in the same order.  The heart rate
  ## between two stretches (a pause) goes to the nearer, the cut being half way through the gap; before the first and
  ## after the last, to those.  Each piece between two readings counts at its middle (readings are a second or so apart).
  ## A stretch with no impulse has a lump of 0 at its middle, so that every stretch has one.  Nothing if there are no
  ## stretches.
  if stretches.len == 0:
    return
  var cuts = newSeq[float](stretches.len - 1)
  for k in 0 ..< cuts.len:
    cuts[k] = 0.5 * float(stretches[k].endT + stretches[k + 1].startT)
  var total = newSeq[float](stretches.len)
  var weighted = newSeq[float](stretches.len) # the sum of impulse times time
  var k = 0 # the stretch the current time is in
  for i in 1 ..< readings.len:
    let (u0t, h0) = readings[i - 1]
    let (u1t, h1) = readings[i]
    let (t0, t1) = (float(int64(u0t)), float(int64(u1t)))
    if t1 <= t0 or t1 - t0 > float(m.maxGapS):
      continue
    let u0 = level(zoneOf(float(h0), h), m)
    let u1 = level(zoneOf(float(h1), h), m)
    var cur = t0
    var uCur = u0
    while cur < t1:
      while k < cuts.len and cur >= cuts[k]:
        inc k
      let nxt =
        if k < cuts.len:
          min(t1, cuts[k])
        else:
          t1
      let uNxt = u0 + (u1 - u0) * (nxt - t0) / (t1 - t0)
      let part = powIntegral(uCur, uNxt, nxt - cur, m.gamma) / unitSeconds
      total[k] += part
      weighted[k] += part * 0.5 * (cur + nxt)
      cur = nxt
      uCur = uNxt
  for j, s in stretches:
    let centre =
      if total[j] > 0:
        weighted[j] / total[j]
      else:
        0.5 * float(s.startT + s.endT)
    result.add (int64(round(centre)), total[j])

## The training impulse of an activity's heart rate, by stretch of riding.  Pure.
##
## The readings (time, beats per minute) of an activity are cut into runs (`runsOf`) wherever they do not say what the
## heart did: at a pause, and at a gap.  What is between two runs counts for nothing: in the impulse, the time in the
## zones and the average.
##
## From the runs: the heart-rate zone at each
## reading, a number from 1 to the number of zones (from the user's threshold heart rate and zone edges); the zone
## between two readings is a straight line in time; the impulse of an instant is
## `((zone - zero) / (one - zero)) ^ gamma`, clipped at 0; and the impulse of a stretch of riding
## (the importer's `readStretches`) is the integral of that over the time the readings cover, kept as one
## lump at its centre (the time weighted by the impulse).  Fitness and fatigue are then exact sums
## of decaying lumps: measured against an impulse worked out by the minute, the largest difference
## in a day-end's fatigue over the author's history is 0.1.  The unit is the Python original's: the impulse "per 10 seconds"
## (an effort at the model's `one` for 10 seconds is 1: the top of six zones, by default).  The original works on a 10-second grid for the sake of
## pandas; this integrates exactly, so an irregular recording interval has no effect.

import std/[math, options]
import ../../../core/ids
import ../../library/ride/stretch
import ../../library/time/time
import ../../library/ui/about
import ../../spine/user/zones
import ../tags/tag

{.push raises: [].}

const unitSeconds* = 10.0 ## the impulse is "per 10 seconds"

const maxGapS* = 60
  ## two readings further apart than this are a gap in the heart rate (the strap lost contact).  Nearer than that they may
  ## only be sparse: some devices record every few seconds

type
  Runs* = seq[seq[(UnixTime, int)]]
    ## readings of the heart rate (beats per minute) with no pause or gap within a run (made by `runsOf`): in each, the
    ## time goes up, by `maxGapS` at most

  Model* = object
    id*: ModelId
    name*: string
    gamma*, zero*, one*: float
    fitnessDecayD*, fatigueDecayD*: float
    fitnessScale*, fatigueScale*: float
      ## the weights of the curves in form: `fitnessScale * fitness - fatigueScale * fatigue`
    patterns*: seq[TagPattern]
      ## the activities that count: those with a tag matching every one (none: all of them)

  Stretch* = tuple[startT, endT: int64]
    ## a stretch of riding: its first and last second (Unix seconds, plain: arithmetic)

  Lump* = tuple[t: int64, value: float]
    ## an impulse counted at one instant (Unix seconds)

func defaultModel*(): Model =
  ## The program's model, `default`: the values the original uses.  Made at a rebuild, and selected for a new user.
  Model(
    name: "default",
    gamma: 2,
    zero: 1,
    one: 6,
    fitnessDecayD: 42,
    fatigueDecayD: 7,
    fitnessScale: 1,
    fatigueScale: 5,
  )

func sameImpulse*(a, b: Model): bool =
  ## Whether the two give the same impulses (the decays, the scales and the patterns do not change them).
  a.gamma == b.gamma and a.zero == b.zero and a.one == b.one

func problem*(m: Model): Option[string] =
  ## Why a model cannot be used (none if it can).
  if not (m.gamma > 0):
    return some("gamma must be above 0")
  if not (m.zero < m.one):
    return some("zero must be less than one")
  if not (m.fitnessDecayD > 0 and m.fatigueDecayD > 0):
    return some("the decay times must be above 0")
  if not (m.fitnessScale > 0 and m.fatigueScale > 0):
    return some("the scales must be above 0")

func runsOf*(readings: openArray[(UnixTime, int)], breaks: openArray[Break]): Runs =
  ## The readings, in time order, cut where the timer was stopped (the breaks of `stretch.timeBreaks`, in time order: as
  ## the active time is) and at each gap.
  var next = 0 # (the first break that does not end before the reading)
  for i, r in readings:
    if i == 0:
      result.add @[r]
      continue
    let before = readings[i - 1][0]
    while next < breaks.len and
        (breaks[next].endT <= before or breaks[next].kind notin timeBreaks):
      inc next
    let stopped = next < breaks.len and breaks[next].startT < r[0]
    let s = int64(r[0]) - int64(before)
    if stopped or s <= 0 or s > int64(maxGapS):
      result.add @[r]
    else:
      result[^1].add r

func zoneOf*(bpm: float, h: Heart): float =
  ## The heart-rate zone, from 1 to the number of zones: 1 up to the first edge, then rising from one whole number
  ## to the next across each band, and the last above the last edge.  The edges are the exact percentages, as
  ## rounding them (`bandOf`) would move every value between them.
  var lower = 0.0
  for i, edge in h.zones.edges:
    let upper = edge * float(h.fthr) / 100
    if bpm <= upper:
      return
        if i == 0:
          1.0
        else:
          float(i + 1) + (bpm - lower) / (upper - lower)
    lower = upper
  float(h.zones.count)

func bandOf*(bpm: float, h: Heart): int =
  ## The heart-rate zone a reading is in, a whole number from 1 to the number of zones: 1 below the first limit, the last
  ## from the last.
  for i, limit in h.limits:
    if bpm < float(limit):
      return i + 1
  h.zones.count

type InZones* = object ## the time a ride's heart rate spent in each zone
  seconds*: seq[float] ## of each zone, zone 1 first
  stretches*: Bands ## when it was in which (from 1)
  average*: float ## the heart rate, over that time
  highest*: int

iterator pieces(runs: Runs): tuple[a, b: (UnixTime, int)] =
  ## Each piece between two readings of a run.
  for run in runs:
    for i in 1 ..< run.len:
      yield (run[i - 1], run[i])

func seconds(a, b: (UnixTime, int)): float =
  float(int64(b[0]) - int64(a[0]))

func heartFigures*(runs: Runs): Option[tuple[average: float, highest: int]] =
  ## The average heart rate over the pieces (each at its first reading), and the highest of their readings; none if there
  ## are none.
  var total, weighted = 0.0
  var highest = 0
  for (a, b) in runs.pieces:
    total += seconds(a, b)
    weighted += seconds(a, b) * float(a[1])
    highest = max(highest, max(a[1], b[1]))
  if total > 0:
    some((weighted / total, highest))
  else:
    none(tuple[average: float, highest: int])

func inZones*(runs: Runs, h: Heart): InZones =
  ## The seconds spent in each zone: each piece in the zone of its first reading.
  result.seconds = newSeq[float](h.zones.count)
  for (a, b) in runs.pieces:
    let zone = bandOf(float(a[1]), h)
    result.seconds[zone - 1] += seconds(a, b)
    let (start, finish) = (float(int64(a[0])), float(int64(b[0])))
    if result.stretches.len > 0 and result.stretches[^1].band == zone and
        result.stretches[^1].extent.finish == start:
      result.stretches[^1].extent.finish = finish
    else:
      result.stretches.add (Extent(start: start, finish: finish), zone)
  let figures = heartFigures(runs)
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

func stretchImpulse*(
    runs: Runs, stretches: openArray[Stretch], h: Heart, m: Model
): seq[Lump] =
  ## The impulse of each stretch (in time order), at its centre: one lump a stretch, in the same order.  The heart rate
  ## between two stretches goes to the nearer, the cut being half way through the gap; before the first and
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
  for (a, b) in runs.pieces:
    let (t0, t1) = (float(int64(a[0])), float(int64(b[0])))
    let u0 = level(zoneOf(float(a[1]), h), m)
    let u1 = level(zoneOf(float(b[1]), h), m)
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

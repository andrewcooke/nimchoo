## Fitness and fatigue: what the impulses (calc.nim: one lump a stretch of riding) add up to, each fading away
## exponentially.  Pure.
##
## Both curves are the same calculation with a different decay time (42 days for fitness, 7 for fatigue in the default
## model): the value at a time is the sum, over the lumps at or before it, of `value * exp(-(time - lump's time) /
## tau)`, worked out exactly at the times wanted, on no grid.  The curve starts from 0 (choochoo's had a starting
## value).

import std/math
import ./calc

{.push raises: [].}

const secondsPerDay = 86400'i64

func curveAt*(
    lumps: openArray[Lump], tauDays: float, times: openArray[int64]
): seq[float] =
  ## The curve at each of `times` (in order), from `lumps` (in time order).  A lump counts from its own instant: at it,
  ## and after.
  let tau = tauDays * float(secondsPerDay)
  var y = 0.0 # the value just after the last lump counted
  var at = 0'i64 # that lump's time
  var k = 0
  for t in times:
    while k < lumps.len and lumps[k].t <= t:
      y = y * exp(-float(lumps[k].t - at) / tau) + lumps[k].value
      at = lumps[k].t
      inc k
    result.add(
      if k == 0:
        0.0
      else:
        y * exp(-float(t - at) / tau)
    )

type Which* = enum
  ## which of a model's curves: fitness and fatigue scaled by the model's scales, and form their difference
  wFitness = "fitness"
  wFatigue = "fatigue"
  wForm = "form"

func scaledCurve*(
    m: Model, lumps: seq[Lump], which: Which, times: seq[int64]
): seq[float] =
  ## The curve at each time, scaled as the model says (`fitness-scale * fitness - fatigue-scale * fatigue` for form).
  let fit = curveAt(lumps, m.fitnessDecayD, times)
  let fat = curveAt(lumps, m.fatigueDecayD, times)
  for k in 0 ..< times.len:
    result.add(
      case which
      of wFitness:
        m.fitnessScale * fit[k]
      of wFatigue:
        m.fatigueScale * fat[k]
      of wForm:
        m.fitnessScale * fit[k] - m.fatigueScale * fat[k]
    )

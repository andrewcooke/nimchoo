## The models: each a curve, what the impulses of the rides (calc.nim: one lump a stretch of riding) add up to, each
## fading away exponentially.  Pure.
##
## The value at a time is the sum, over the lumps at or before it, of `value * exp(-(time - lump's time) / tau)`, over
## `tau` (the decay time, in days), worked out exactly at the times wanted, on no grid.  So it is an average: the
## impulse a day of late, the later days counting more; a rider who does the same every day comes to that, whatever
## the decay time, and models can be compared.  The curve starts from 0 (choochoo's had a starting value).

import std/[math, options]
import ../../../core/ids
import ../tags/tag
import ./calc

{.push raises: [].}

type Model* = object
  id*: ModelId
  name*: string
  selected*: bool
  impulse*: string ## the name of the user's impulse that it adds up
  decayD*: float
  patterns*: seq[TagPattern]
    ## the activities that count: those with a tag matching every one (none: all of them)

const
  fitnessName* = "fitness"
  fatigueName* = "fatigue" ## the models that the calendar's shades are of

func startingModels*(): seq[Model] =
  ## The models a new user is given: the decay times the original uses.
  for (name, days) in [(fitnessName, 42.0), (fatigueName, 7.0)]:
    result.add Model(
      name: name, selected: true, impulse: startingImpulse().name, decayD: days
    )

func sameValues*(a, b: Model): bool =
  ## Whether the two are the same but for their names.
  a.impulse == b.impulse and a.decayD == b.decayD and a.patterns == b.patterns

func problem*(m: Model): Option[string] =
  ## Why a model cannot be used (none if it can).
  if not (m.decayD > 0):
    return some("the decay time must be above 0")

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
        y * exp(-float(t - at) / tau) / tauDays
    )

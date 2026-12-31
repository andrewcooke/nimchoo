## The fastest stretch of a ride that covers an amount of something that only grows along it (the distance): two
## pointers over the running total, so one pass whatever the amount.  The stretch starts at a sample and ends where the
## total, between two samples, reaches the amount (interpolated, so that every stretch covers the amount exactly).
## Pure.

import std/options
import ../../library/readings/readings
import ../../library/time/time

{.push raises: [].}

type Window* = object ## the fastest stretch that covers the amount
  startT*: float ## Unix seconds
  elapsedS*: float

func fastest*(running: openArray[Sample], amount: float): Option[Window] =
  ## The stretch of a running total (never falling) that covers `amount` (more than zero) in the least time, the first
  ## of those equal; none if the whole of it covers less.
  doAssert amount > 0.0
  var j = 0
  for i in 0 ..< running.len:
    let goal = running[i].v + amount
    j = max(j, i + 1)
    while j < running.len and running[j].v < goal:
      inc j
    if j >= running.len:
      break
    let (a, b) = (running[j - 1].v, running[j].v)
    let endT =
      if b > a:
        running[j - 1].t.seconds +
          (goal - a) / (b - a) * (running[j].t.seconds - running[j - 1].t.seconds)
      else:
        running[j].t.seconds
    let elapsed = endT - running[i].t.seconds
    if result.isNone or elapsed < result.get.elapsedS:
      result = some(Window(startT: running[i].t.seconds, elapsedS: elapsed))

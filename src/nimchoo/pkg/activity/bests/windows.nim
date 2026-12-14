## The fastest stretch of a ride that covers an amount of something that only grows along it (the distance, the height
## climbed): two pointers over the running total, so one pass whatever the amount.  The stretch starts at a sample and
## ends where the total, between two samples, reaches the amount (interpolated, so that every stretch covers the amount
## exactly).  Pure.

import std/options

{.push raises: [].}

type
  Running* = object ## a running total with its times, in time order
    t*: seq[float] ## Unix seconds
    total*: seq[float] ## from the start, never falling

  Window* = object ## the fastest stretch that covers the amount
    startT*: float ## Unix seconds
    elapsedS*: float

func fastest*(r: Running, amount: float): Option[Window] =
  ## The stretch that covers `amount` (more than zero) in the least time, the first of those equal; none if the whole
  ## of it covers less.
  doAssert amount > 0.0 and r.t.len == r.total.len
  var j = 0
  for i in 0 ..< r.t.len:
    let goal = r.total[i] + amount
    j = max(j, i + 1)
    while j < r.t.len and r.total[j] < goal:
      inc j
    if j >= r.t.len:
      break
    let (a, b) = (r.total[j - 1], r.total[j])
    let endT =
      if b > a:
        r.t[j - 1] + (goal - a) / (b - a) * (r.t[j] - r.t[j - 1])
      else:
        r.t[j]
    let elapsed = endT - r.t[i]
    if result.isNone or elapsed < result.get.elapsedS:
      result = some(Window(startT: r.t[i], elapsedS: elapsed))

func atTime*(r: Running, t: float): float =
  ## The total at the time `t`, between the samples either side (the first or the last outside them); `r` has some.
  doAssert r.t.len > 0
  if t <= r.t[0]:
    return r.total[0]
  for j in 1 ..< r.t.len:
    if r.t[j] >= t:
      let span = r.t[j] - r.t[j - 1]
      return
        if span > 0:
          r.total[j - 1] + (t - r.t[j - 1]) / span * (r.total[j] - r.total[j - 1])
        else:
          r.total[j]
  r.total[^1]

## A stretch of riding as the climb detector wants it: the ride's altitude (`blend`), with the position and the time, at
## even steps of `stepM` along the ground.  Made by `blend.profileOf` from the blend's own steps (the steps it smooths
## on are these), and the climbs take nothing else: they never see the device's altitude.  Pure.

{.push raises: [].}

const stepM* = 5.0
  ## metres between samples: about the density of the recorded points of a bike ride

type Profile* = object
  step*: float ## metres between samples (`stepM`)
  elev*: seq[float] ## altitude in metres; NaN where there is none
  lon*, lat*: seq[float] ## position
  t*: seq[float] ## Unix seconds

func isNaN(x: float): bool =
  x != x

func len*(p: Profile): int =
  ## The number of points.
  p.elev.len

func validRuns*(elev: openArray[float]): seq[Slice[int]] =
  ## The stretches without NaN (as index ranges), each at least two samples long.
  var start = -1
  for i in 0 .. elev.len:
    let ok = i < elev.len and not elev[i].isNaN
    if ok and start < 0:
      start = i
    if not ok and start >= 0:
      if i - start >= 2:
        result.add start ..< i
      start = -1

func gradients*(p: Profile, lengthM: float): seq[float] =
  ## The gradient (per cent) at each point: from `lengthM` / 2 before it to as far after, or as much of that as there is
  ## (at the ends, and beside a hole); NaN with less than half of it.
  let half = max(1, int(lengthM / 2 / p.step))
  result = newSeq[float](p.len)
  for g in result.mitems:
    g = NaN
  for run in validRuns(p.elev):
    for i in run:
      let (a, b) = (max(run.a, i - half), min(run.b, i + half))
      if b - a >= half:
        result[i] = 100.0 * (p.elev[b] - p.elev[a]) / (float(b - a) * p.step)

## The fastest stretch of a ride that gains a height, from its start to its end, by the rules of a climb
## (`altitude/rules`): no descent on the way of more than `maxReversal` of the gain, a gradient of `minGradient` to
## `maxGradient`, and within one stretch of riding.  From each step of the profile, the first later place so much
## higher: found in one pass from the end, over the steps that are higher than all between, and refused if it is over
## too big a descent.  The end is interpolated between two steps, so that every stretch gains the height exactly.  Pure.

import std/[algorithm, options]
import ../altitude/[profile, rules]
import ./windows

{.push raises: [].}

type Step = tuple[height: float, at: int]

func lower(a: Step, height: float): int =
  ## The order of steps with the highest first, to look a height up in them.
  cmp(height, a.height)

func add(steps: var seq[Step], height: float, at: int) =
  ## Add a step, which hides those no higher than it: the rest are the higher, the highest first.
  while steps.len > 0 and steps[^1].height <= height:
    discard steps.pop
  steps.add (height, at)

func startsWithin(elev: openArray[float], drop: float): seq[int] =
  ## For each step, the first from which the way to it has no descent of more than `drop`.
  var peaks: seq[Step] # (the steps higher than all after them)
  var first = 0
  for i, e in elev:
    let over = peaks.lowerBound(e + drop, lower) # (those more than the drop above it)
    if over > 0:
      first = max(first, peaks[over - 1].at + 1)
    peaks.add(e, i)
    result.add first

func fastestIn(elev, t: openArray[float], step, gainM: float): Option[Window] =
  ## The fastest in a run of steps that all have an altitude.
  let from0 = startsWithin(elev, maxReversal * gainM)
  var higher: seq[Step] # (the steps after this one that are higher than all between)
  for i in countdown(elev.high, 0):
    let goal = elev[i] + gainM
    let reaching = higher.upperBound(goal, lower) # (those at the goal or over it)
    if reaching > 0:
      let j = higher[reaching - 1].at
      let gradient = 100.0 * gainM / (float(j - i) * step)
      if i >= from0[j] and gradient in minGradient .. maxGradient:
        let part = (goal - elev[j - 1]) / (elev[j] - elev[j - 1])
        let elapsed = t[j - 1] + part * (t[j] - t[j - 1]) - t[i]
        if result.isNone or elapsed <= result.get.elapsedS:
          result = some(Window(startT: t[i], elapsedS: elapsed))
    higher.add(elev[i], i)

func fastestGain*(profiles: openArray[Profile], gainM: float): Option[Window] =
  ## The stretch of the ride (its stretches of riding) that gains `gainM` (more than zero) in the least time, the first
  ## of those equal; none if no part of it does, as a climb.
  doAssert gainM > 0.0
  for p in profiles:
    for run in validRuns(p.elev):
      let w = fastestIn(
        p.elev.toOpenArray(run.a, run.b), p.t.toOpenArray(run.a, run.b), p.step, gainM
      )
      if w.isSome and (result.isNone or w.get.elapsedS < result.get.elapsedS):
        result = w

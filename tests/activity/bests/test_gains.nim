import std/[math, options, sequtils, unittest]
import nimchoo/pkg/activity/altitude/[profile, rules]
import nimchoo/pkg/activity/bests/[gains, windows]

func ridden(elev: seq[float], seconds = 1.0): Profile =
  ## A profile, `seconds` for each step of 5 m.
  Profile(step: 5.0, elev: elev, t: toSeq(0 ..< elev.len).mapIt(float(it) * seconds))

func road(parts: openArray[(int, float)]): seq[float] =
  ## The altitude of a road from 100 m: so many steps, each rising so much, a part after another.
  result = @[100.0]
  for (steps, rise) in parts:
    for k in 1 .. steps:
      result.add result[^1] + rise

suite "bests: the fastest gain":
  test "the height from start to end, in the least time, its end interpolated; none if it is not reached":
    # 100 m at 5%, then 100 m at 10%
    let p = ridden(road([(400, 0.25), (200, 0.5)]))
    let w = fastestGain([p], 80.0).get
    check abs(w.elapsedS - 160.0) < 1e-6 and w.startT == 400.0
    check abs(fastestGain([p], 80.1).get.elapsedS - 160.2) < 1e-6
    check fastestGain([p], 200.1).isNone
    check fastestGain(newSeq[Profile](), 80.0).isNone

  test "climbs with a descent between do not add up":
    let hill = @[(200, 0.5), (200, -0.5)] # 100 m up and down
    let p = ridden(road(hill & hill & hill))
    check fastestGain([p], 80.0).isSome
    check fastestGain([p], 160.0).isNone

  test "a descent of up to a tenth of the gain is part of the climb, and one of more ends it":
    func dipped(down: int): Option[Window] =
      fastestGain([ridden(road([(160, 0.5), (down, -0.5), (240, 0.5)]))], 160.0)

    check maxReversal == 0.1
    check abs(dipped(30).get.elapsedS - 380.0) < 1e-6 # (80 m, 15 m down, 95 m)
    check dipped(34).isNone # (17 m)

  test "nothing less steep than a climb, nor steeper than any road":
    check fastestGain([ridden(road([(1000, 0.16)]))], 80.0).isSome # (3.2%)
    check fastestGain([ridden(road([(1000, 0.14)]))], 80.0).isNone # (2.8%)
    check fastestGain([ridden(road([(1000, 2.5)]))], 80.0).isNone # (50%)

  test "not across a break in the riding, nor where there is no altitude; the fastest of the stretches":
    let half = road([(120, 0.5)]) # 60 m
    let (a, b) = (ridden(half), ridden(half.mapIt(it + 60)))
    check fastestGain([a, b], 80.0).isNone
    check fastestGain([ridden(half & @[NaN] & half.mapIt(it + 60))], 80.0).isNone
    let whole = road([(200, 0.5)])
    check abs(
      fastestGain([ridden(whole, 3.0), ridden(whole, 2.0)], 80.0).get.elapsedS - 320.0
    ) < 1e-6

  test "the same as trying every start in turn":
    func tried(p: Profile, gain: float): Option[float] =
      for i in 0 ..< p.len:
        var top = p.elev[i]
        for j in i + 1 ..< p.len:
          if p.elev[j] >= p.elev[i] + gain:
            let gradient = 100 * gain / (float(j - i) * p.step)
            if gradient in minGradient .. maxGradient:
              let part =
                (p.elev[i] + gain - p.elev[j - 1]) / (p.elev[j] - p.elev[j - 1])
              let elapsed = p.t[j - 1] + part * (p.t[j] - p.t[j - 1]) - p.t[i]
              result = some(min(elapsed, result.get(Inf)))
            break
          top = max(top, p.elev[j])
          if top - p.elev[j] > maxReversal * gain:
            break

    for seed in 1 .. 20:
      # (hills of three sizes, over each other)
      var p = ridden(
        toSeq(0 ..< 1500).mapIt(
          100 * sin(float(it) / 200 + float(seed)) + 8 * sin(float(it * seed) / 31) +
            3 * sin(float(it) / 7)
        )
      )
      for k in 1 ..< p.t.len:
        p.t[k] = p.t[k - 1] + 1 + float((k * seed) mod 5)
      for gain in [20.0, 80.0, 160.0]:
        let (w, slow) = (fastestGain([p], gain), tried(p, gain))
        check w.isSome == slow.isSome
        if w.isSome:
          check abs(w.get.elapsedS - slow.get) < 1e-6

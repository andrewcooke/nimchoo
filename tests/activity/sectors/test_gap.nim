import std/[math, sequtils, strutils, unittest]
import nimchoo/core/line
import nimchoo/pkg/activity/sectors/gap

const metre = 360.0 / (2.0 * PI * 6_371_008.8) ## degrees of longitude, on the equator

func way(
    xs: seq[float], speed = 5.0, stops: seq[(int, float)] = @[], north = 0.0
): Trace =
  ## A way through places `xs` metres east (and `north` metres north), at a speed; at each step of `stops` a wait of so
  ## many seconds.
  var t = 0.0
  for i, x in xs:
    if i > 0:
      t += abs(x - xs[i - 1]) / speed
    for (at, wait) in stops:
      if at == i:
        t += wait
    result.lon.add x * metre
    result.lat.add north * metre
    result.t.add t

func straight(metres: int): seq[float] =
  ## A step each 5m.
  toSeq(0 .. metres div 5).mapIt(5.0 * float(it))

func texts(ls: seq[Line]): seq[string] =
  ls.mapIt(it.text)

suite "sectors: how far one effort is ahead of another":
  test "level with itself; twice as fast, ahead by more all along, to the difference of their times at the end":
    let slow = way(straight(1000), 5)
    let fast = way(straight(1000), 10, north = 8) # (8m to the side: the other lane)
    check gapTo(slow, slow, 5).allIt(it == 0)
    let g = gapTo(fast, slow, 5)
    check g.len == 41 # (each 25m)
    check abs(g[0]) < 1 and abs(g[^1] - 100) < 1
    for j, gap in g:
      check abs(gap - 100 * float(j) / 40) <= 2
    check abs(gapTo(slow, fast, 5)[^1] + 100) < 1 # (behind)

  test "places far apart, the last of them before the end, are matched as close ones are":
    let (slow, fast) = (way(straight(1000), 5), way(straight(1000), 10))
    for every in [1, 7, 30, 90]:
      for j, gap in gapTo(fast, slow, every):
        check abs(gap - float(j * every) / 2) <= 1

  test "a stop is a cliff where it was, and no slope elsewhere":
    let ridden = way(straight(1000))
    let stopped = way(straight(1000), stops = @[(100, 60.0)]) # (500m along)
    let g = gapTo(stopped, ridden, 5)
    check g[0 .. 18].allIt(abs(it) <= 2) and g[22 .. ^1].allIt(abs(it + 60) <= 2)

  test "matched by place, not by distance: a wander of one of them near the start does not shift the rest":
    # (there and back, 25m, at 100m along: 50m more in all, and so 10s)
    let wander =
      straight(100) & @[105.0, 110, 115, 120, 125, 120, 115, 110, 105, 100] &
      straight(1000)[21 .. ^1]
    let (a, b) = (way(straight(1000), stops = @[(100, 60.0)]), way(wander))
    let g = gapTo(b, a, 5)
    # `b` is 10s behind from the wander on, then 50s ahead from the place of the other's stop: at 500m, its step 110
    check g[8 .. 20].allIt(abs(it + 10) <= 3) and g[24 .. ^1].allIt(abs(it - 50) <= 3)

  test "one of a single place, or far shorter than the other, has a gap too":
    check gapTo(way(@[0.0]), way(straight(1000)), 5) == @[0.0]
    check gapTo(way(straight(1000)), way(@[0.0]), 5).len == 41
    check gapTo(way(straight(30)), way(straight(1000)), 5).len == 2

  test "the scale fits four efforts in five: its dots their range (no gap in it), its colours the greatest gap":
    func to(x: float): seq[float] =
      @[0.0, x]

    let s = gapScale(@[to(-70), to(-35), to(35), to(14), to(-1000)])
    check s.dot == 10 and s.full == 70
    check gapScale(@[to(-70), to(-140)]).dot == 20 # (of two, both)
    check gapScale(@[@[-35.0, 35.0]]) == GapScale(dot: 10, full: 35)
    check gapScale(@[to(0)]).dot == 1 # (never less than a second)

suite "sectors: the gap drawn in two rows":
  let scale = GapScale(dot: 10, full: 70)

  test "the line of no gap is where the effort's line fits: at the top for one behind, at the bottom for one ahead":
    let behind = gapLines(@[0.0, -10, -20, -30, -40, -50, -60, -70], scale, 6, 5).texts
    check behind == @["   0 ⠑⢄⠁⠁⠁⠁", "       ⠑⢄  "]
    let ahead = gapLines(@[0.0, 10, 20, 30, 40, 50, 60, 70], scale, 6, 5).texts
    check ahead == @["       ⡠⠊  ", "   0 ⡠⠊⡀⡀⡀⡀"]
    let level = gapLines(@[0.0, 0, 0, 0], scale, 4, 5).texts
    check level.countIt("0" in it) == 1 and level.countIt(it.strip.len > 0) == 1

  test "one too far behind goes along the bottom, what it was ahead still shown, and the other way round":
    let lost = gapLines(@[20.0, 20, -500, -500, -500, -500], scale, 3, 5).texts
    check lost[0].startsWith("   0 ") and lost[1].endsWith("⣀")
    let won = gapLines(@[-20.0, -20, 500, 500, 500, 500], scale, 3, 5).texts
    check won[1].startsWith("   0 ") and won[0].endsWith("⠉")

  test "the colour is the gap's, wherever the line of no gap is; that line is in `hide`":
    proc shades(gap: seq[float]): seq[string] =
      for l in gapLines(gap, scale, 4, 5):
        for s in l:
          if s.styles.len == 2:
            check s.styles[0] == anyStyle(gapStyle)
            result.add $s.styles[1]

    check shades(@[0.0, 0]) == @["0.50"]
    check shades(@[-70.0, -70]) == @["0.00"]
    check shades(@[35.0, 35]) == @["0.75"]
    check shades(@[700.0, 700]) == @["1.00"]
    let zero = gapLines(@[], scale, 3, 5)
    check zero.texts.countIt("0" in it) == 1
    for l in zero:
      check l.filterIt(it.styles.len > 0).allIt(it.styles == @[styleName"hide"])
      check l.filterIt(it.styles.len > 0).len in [0, 3]

## Finding the paths ridden often (segments/detect.nim): made-up visits to the cells of the grid.

import std/[algorithm, sequtils, strutils, tables, unittest]
import nimchoo/core/ids
import nimchoo/pkg/library/geo/cells
import nimchoo/pkg/activity/segments/detect

const
  iy0 = 90 * 1024 # (the equator)
  w = 1 shl bits # (fine cells across a coarse one)

proc ride(id: int, xs: seq[int], iy = iy0, t0 = 0): seq[Visit] =
  ## Visits to the fine cells `xs` along a row, ten seconds each.
  for k, x in xs:
    let t = int64(t0 + 10 * k)
    result.add (ActivityId(id), cell(x, iy), t, t + 9)

proc rides(visits: seq[seq[Visit]]): Ridden =
  blocksOf(visits.concat)

func east(a, b: int): seq[int] =
  toSeq(a .. b)

func west(a, b: int): seq[int] =
  toSeq(countdown(b, a))

func coarse(xs: seq[int], iy = iy0): seq[Cell] =
  ## The coarse cells of fine ones along a row, each once.
  for x in xs:
    let c = coarsen(cell(x, iy), bits)
    if result.len == 0 or result[^1] != c:
      result.add c

suite "segments: the rides as paths":
  test "a ride's visits to the fine cells of one coarse cell are one block":
    let r = blocksOf(ride(1, toSeq(0 ..< w) & @[w, w]))
    check r[ActivityId(1)].mapIt(it.fine) ==
      @[w, 2] # (the first coarse cell's; then one fine cell twice)
    check r[ActivityId(1)][0].tIn == 0 and r[ActivityId(1)][0].tOut == 10 * (w - 1) + 9

  test "the passes along a path, and the one of median length first":
    var visits: seq[seq[Visit]]
    for i in 1 .. 10:
      visits.add ride(i, east(0, 41), t0 = 1000 * i)
    let r = rides(visits)
    let path = chosenOf(r)[0].cells
    let passes = passesOf(path, r, startsOf(r))
    check passes.len == 10
    let p = passes[0]
    let last = 41 div w # (the last coarse cell; it holds fine cells from last * w to 41)
    check p.leadIn == 1000 and p.start == 1000 + 10 * (w - 1) + 9 and
      p.finish == 1000 + 10 * last * w and p.leadOut == 1419
      # (in the first cell until it has been through w fine cells, in the last from fine cell last * w)
    check p.fine == last * w - w
      # (the fine cells between the first coarse cell and the last)
    check byMedian(passes)[0].start == passes[^1].start # (all alike: the latest first)
    check abs(path.lengthM - float(last * w) * 108.6) < 2
      # (a step of a coarse cell, w/1024 degree, for each)
    check keyOf(path) == path.mapIt($int64(it)).join(",")

proc along(id: int, cells: seq[(int, int)]): seq[Visit] =
  ## Visits to the fine cells (x, y), ten seconds each.
  for k, (x, y) in cells:
    result.add (ActivityId(id), cell(x, y), int64(10 * k), int64(10 * k + 9))

func row(a, b: int, y = iy0): seq[(int, int)] =
  for x in (if a <= b: toSeq(a .. b) else: toSeq(countdown(a, b))):
    result.add (x, y)

func column(x, a, b: int): seq[(int, int)] =
  for y in (if a <= b: toSeq(a .. b) else: toSeq(countdown(a, b))):
    result.add (x, y)

suite "segments: choosing the paths":
  test "a road ridden whole by three rides is chosen; by two it is not":
    var visits: seq[seq[Visit]]
    for i in 1 .. 3:
      visits.add ride(i, east(0, 41))
    let chosen = chosenOf(rides(visits))
    check chosen.len == 1
    check chosen[0].cells == coarse(east(0, 41)) and chosen[0].rides == 3
    check chosenOf(rides(visits[0 .. 1])).len == 0

  test "a road shorter than the least length is not chosen":
    var visits: seq[seq[Visit]]
    for i in 1 .. 3:
      visits.add ride(i, east(0, 3)) # (two coarse cells, one step)
    check chosenOf(rides(visits)).len == 0

  test "a busy road inside rarer routes is a segment of its own":
    # twelve rides along a road, three from each pair of the ways in (from the north or south) and out
    var visits: seq[seq[Visit]]
    var id = 0
    for into in [column(0, iy0 + 10, iy0 + 1), column(0, iy0 - 10, iy0 - 1)]:
      for onto in [column(41, iy0 + 1, iy0 + 10), column(41, iy0 - 1, iy0 - 10)]:
        for i in 1 .. 3:
          inc id
          visits.add along(id, into & row(0, 41) & onto)
    let chosen = chosenOf(rides(visits))
    check chosen.len == 1
    check chosen[0].cells == coarse(east(0, 41)) and chosen[0].rides == 12

  test "a part of a path chosen is a segment too, if twice as many rides went along it":
    func parts(whole, more: int): seq[seq[Cell]] =
      ## What is chosen of a long road that `whole` rides took, and `more` a part of.
      var visits: seq[seq[Visit]]
      for i in 1 .. whole:
        visits.add ride(i, east(0, 199), t0 = 1000 * i)
      for i in 1 .. more:
        visits.add ride(100 + i, east(80, 119), t0 = 100000 + 1000 * i)
      chosenOf(rides(visits)).mapIt(it.cells)

    check parts(5, 5) == @[coarse(east(0, 199)), coarse(east(80, 119))]
    check parts(6, 5) == @[coarse(east(0, 199))]

  test "one lap of a loop ridden twice round is a segment too, if enough rides did only that":
    func round(id, laps: int): seq[Visit] =
      ## A block round and round, from its corner.
      let lap =
        toSeq(0 .. 39).mapIt((it, 0)) & toSeq(1 .. 39).mapIt((39, it)) &
        toSeq(countdown(38, 0)).mapIt((it, 39)) & toSeq(countdown(38, 1)).mapIt((0, it))
      for n in 0 ..< laps * lap.len:
        let (x, y) = lap[n mod lap.len]
        let t = int64(10000 * id + 10 * n)
        result.add (ActivityId(id), cell(x, iy0 + y), t, t + 9)

    let twice = toSeq(1 .. 5).mapIt(it.round(2))
    check chosenOf(rides(twice)).len == 1
    let both =
      chosenOf(rides(twice & toSeq(6 .. 10).mapIt(it.round(1)))).mapIt(it.cells.len)
    check both.len == 2 and both[0] == 2 * both[1] - 1
      # (a lap ends in the cell it starts in)

  test "a road ridden both ways is chosen each way":
    var visits: seq[seq[Visit]]
    for i in 1 .. 3:
      visits.add ride(i, east(0, 41))
      visits.add ride(10 + i, west(0, 41))
    check chosenOf(rides(visits)).mapIt(it.cells).sorted(
      proc(a, b: CellPath): int =
        cmp(int64(a[0]), int64(b[0]))
    ) == @[coarse(east(0, 41)), coarse(west(0, 41))]

  test "the choice is the same whatever the order of the rides":
    var visits: seq[seq[Visit]]
    for i in 1 .. 5:
      visits.add along(i, row(0, 41) & column(41, iy0 + 1, iy0 + 30))
    for i in 6 .. 9:
      visits.add along(i, row(0, 61))
    for i in 10 .. 12:
      visits.add along(i, column(50, iy0 - 30, iy0 - 1) & row(50, 90))
    var reversed: seq[Visit]
    for v in visits.concat:
      reversed.add (ActivityId(100 - int64(v.activity)), v.cell, v.tIn, v.tOut)
    let chosen = chosenOf(blocksOf(visits.concat))
    check chosen.len >= 2
    check chosenOf(blocksOf(reversed)) == chosen

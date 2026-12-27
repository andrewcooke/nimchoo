## Finding the paths ridden often (segments/detect.nim): made-up visits to the cells of the grid.

import std/[algorithm, options, sequtils, strutils, tables, unittest]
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

  test "a busy road inside rarer routes that are little longer is a segment, and they are not":
    # twelve rides along a road, three from each pair of the ways in (from the north or south) and out
    var visits: seq[seq[Visit]]
    var id = 0
    for into in [column(0, iy0 + 6, iy0 + 1), column(0, iy0 - 6, iy0 - 1)]:
      for onto in [column(41, iy0 + 1, iy0 + 6), column(41, iy0 - 1, iy0 - 6)]:
        for i in 1 .. 3:
          inc id
          visits.add along(id, into & row(0, 41) & onto)
    let chosen = chosenOf(rides(visits))
    check chosen.len == 1
    check chosen[0].cells == coarse(east(0, 41)) and chosen[0].rides == 12

  test "a part of a path chosen is a segment too, unless it is nearly as long; so are two that only overlap a little":
    func chosen(parts: varargs[tuple[rides, first, last: int]]): seq[seq[Cell]] =
      ## What is chosen of a road of which so many rides took each part.
      var visits: seq[seq[Visit]]
      var id = 0
      for p in parts:
        for i in 1 .. p.rides:
          inc id
          visits.add ride(id, east(p.first, p.last), t0 = 1000 * id)
      chosenOf(rides(visits)).mapIt(it.cells)

    let whole = coarse(east(0, 199))
    let (part, most) = (coarse(east(80, 199)), coarse(east(40, 199)))
    # (the rides along the whole are along its part too: the part is the more ridden)
    check chosen((5, 0, 199), (5, 80, 199)) == @[part, whole]
    check chosen((5, 0, 199), (5, 40, 199)) == @[most] # (the whole a quarter longer)
    check chosen((5, 0, 119), (5, 108, 227)) ==
      @[coarse(east(0, 119)), coarse(east(108, 227)), coarse(east(108, 119))]
        # (two with a tenth in common, and that, ridden by all)

  test "one lap of a loop ridden twice round is a segment too, whether or not a ride did only that":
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
    for all in [twice, twice & toSeq(6 .. 10).mapIt(it.round(1))]:
      let chosen = chosenOf(rides(all))
      let lap = chosen.filterIt(it.cells.lapOf.isNone)
      check chosen.len == 2 and lap.len == 1 and lap[0].rides == all.len
      check lap[0].cells[0] == lap[0].cells[^1] # (it ends in the cell it starts in)
      check chosen.mapIt(it.cells.high).max == 2 * lap[0].cells.high

  test "a path that is not round again has no lap: there and back, or a loop and a little more":
    func path(xs: seq[int]): CellPath =
      xs.mapIt(cell(it, iy0))
    check path(east(0, 9) & west(0, 8)).lapOf.isNone
    check path(east(0, 9) & east(0, 3)).lapOf.isNone
    check path(east(0, 9) & east(0, 5)).lapOf == some(10)
    check path(east(0, 9) & east(0, 9) & east(0, 9)).lapOf == some(10)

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

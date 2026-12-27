## Finding the stretches of road ridden often, from the cells the rides went through (`route_cell`).  Pure.
##
## The cells are coarsened to `bits` (400 m across), and each ride becomes the list of coarse cells it went through,
## one visit each (consecutive visits to one cell made one): a path.  The candidates are the paths that many rides went
## along whole: maximal at a limit of the `ladder` (`automaton`: that many rides hold it, and no path one cell longer
## is held by as many), and one lap of any that goes round again (`lapOf`: a ride counts once however often it went
## round, so a lap that every ride did twice is in no path of its own), 500 m or more.  They are chosen best first
## (rides × length), whole, each unless it is about the same as one chosen before (`chosenOf`: much of the shorter in
## common, and lengths not far apart), so that a part of a long route is one as well as the whole: the same rides give
## the same choice, whatever their order.
##
## A pass is one ride's run along a whole path, cell after cell: it gives the ride through the path's end cells, where
## the segment's route is cut (`work.nim`: where the rides come together and part) and its leads, the ride beyond the
## gates, where the roads met at the ends are looked for.

import std/[algorithm, options, sequtils, sets, strutils, tables]
import ../../../core/ids
import ../../library/geo/[cells, geo]
import ./automaton

{.push raises: [].}

const
  bits* = 2 ## coarsening of the cells: 400 m across
  ladder* = [20, 10, 5, 3]
    ## the numbers of rides the candidates are maximal at: a road ridden often is a candidate whole, apart from the
    ## longer routes that a few rides took along it; the least is the fewest rides a segment is found with
  minLengthM* = 500.0 ## a segment shorter than this is not made
  commonLimit = 0.2
    ## two paths may be about the same if more than this share of the steps of the shorter are the other's too
  lapsLimit = 1.5 ## a path goes round again if it is so many laps or more
  longerLimit = 1.5
    ## two paths are not about the same if one is more than so many times as long as the other

type
  Visit* = tuple[activity: ActivityId, cell: Cell, tIn, tOut: int64]
    ## a ride in a cell (`route_cell`)

  Block* = object
    ## a ride's visit to a coarse cell (its visits to the fine cells in it, one after another)
    cell*: Cell ## coarse
    tIn*, tOut*: int64
    fine*: int ## how many fine visits it was made of

  Ridden* = Table[ActivityId, seq[Block]] ## the rides as blocks

  CellPath* = seq[Cell] ## coarse cells, in the order they are ridden

  Pass* = object ## one ride's run along a whole path
    activity*: ActivityId
    leadIn*, start*, finish*, leadOut*: int64
      ## when it enters the first cell, leaves it, enters the last cell, and leaves it
    fine*: int ## the fine visits between: about the length of the road ridden, in 100 m

func blocksOf*(visits: openArray[Visit]): Ridden =
  ## The rides as coarse blocks, from visits in order of ride and time.
  for v in visits:
    let c = coarsen(v.cell, bits)
    var blocks = result.mgetOrPut(v.activity, @[])
    if blocks.len > 0 and blocks[^1].cell == c:
      blocks[^1].tOut = v.tOut
      inc blocks[^1].fine
    else:
      blocks.add Block(cell: c, tIn: v.tIn, tOut: v.tOut, fine: 1)
    result[v.activity] = blocks

type Step = tuple[a, b: Cell]

func stepsOf(c: CellPath): HashSet[Step] =
  ## The steps of the path, each once.
  for i in 1 ..< c.len:
    result.incl (c[i - 1], c[i])

func keyOf*(c: CellPath): string =
  ## The path as text, to know it again.
  c.mapIt($int64(it)).join(",")

func lengthM*(c: CellPath): float =
  ## Metres from the middle of the first cell to the middle of the last, cell by cell: about what a ride covers, as the
  ## route cut from it starts and ends half a cell in.
  for i in 1 ..< c.len:
    let (a, b) = (centre(c[i - 1], bits), centre(c[i], bits))
    result += haversine(a.lon, a.lat, b.lon, b.lat)

type Starts* = Table[Cell, seq[tuple[activity: ActivityId, at: int]]]
  ## where each coarse cell is in each ride's blocks

func startsOf*(rides: Ridden): Starts =
  var ids = toSeq(rides.keys)
  ids.sort(
    proc(a, b: ActivityId): int =
      cmp(int64(a), int64(b))
  )
  for id in ids:
    for i, b in rides.getOrDefault(id):
      result.mgetOrPut(b.cell, @[]).add (id, i)

func passesOf*(c: CellPath, rides: Ridden, starts: Starts): seq[Pass] =
  ## The runs of the rides along the whole path, by ride and time.
  for (id, i) in starts.getOrDefault(c[0]):
    let blocks = rides.getOrDefault(id)
    if i + c.high > blocks.high:
      continue
    var whole = true
    for k, cell in c:
      if blocks[i + k].cell != cell:
        whole = false
        break
    if whole:
      let last = i + c.high
      var fine = 0
      for k in i + 1 ..< last:
        fine += blocks[k].fine
      result.add Pass(
        activity: id,
        leadIn: blocks[i].tIn,
        start: blocks[i].tOut,
        finish: blocks[last].tIn,
        leadOut: blocks[last].tOut,
        fine: fine,
      )

func byMedian*(passes: seq[Pass]): seq[Pass] =
  ## The passes, the one of median length first (then those nearest it, the later first): the first that can be cut is
  ## the segment's route, so that a ride with a detour is not taken.
  if passes.len == 0:
    return
  let lengths = passes.mapIt(it.fine).sorted
  let median = lengths[lengths.len div 2]
  result = passes
  result.sort(
    proc(a, b: Pass): int =
      result = cmp(abs(a.fine - median), abs(b.fine - median))
      if result == 0:
        result = cmp(b.start, a.start)
  )

type Candidate* = object ## a path of cells ridden whole by many rides
  cells*: CellPath
  rides*: int ## how many rides went along the whole of it
  lengthM*: float

func lapOf*(c: CellPath): Option[int] =
  ## How many steps a lap has, of a path that goes round the same way again (`lapsLimit`); none: it does not.
  for steps in 1 .. int(float(c.high) / lapsLimit):
    if toSeq(0 .. c.high - steps).allIt(c[it] == c[it + steps]):
      return some(steps)

func lapsIn(candidates: seq[Candidate], rides: Ridden): seq[Candidate] =
  ## One lap of each of the candidates that goes round again, from where it was ridden most often (then its first).
  let starts = startsOf(rides)
  for c in candidates:
    let steps = lapOf(c.cells)
    if steps.isNone:
      continue
    var (cells, most) = (newSeq[Cell](), 0)
    var ridden = 0
    for first in 0 .. c.cells.high - steps.get:
      let lap = c.cells[first .. first + steps.get]
      let passes = passesOf(lap, rides, starts)
      if passes.len > most:
        (cells, most) = (lap, passes.len)
        ridden = passes.mapIt(int64(it.activity)).deduplicate.len
    result.add Candidate(cells: cells, rides: ridden, lengthM: lengthM(cells))

func candidatesOf(rides: Ridden): seq[Candidate] =
  ## The paths of 500 m or more that are maximal at a limit of the `ladder`: ridden whole by at least that many rides,
  ## and no path one cell longer is; and a lap of each that goes round again.
  var ids = toSeq(rides.keys)
  ids.sort(
    proc(a, b: ActivityId): int =
      cmp(int64(a), int64(b))
  )
  var symbolOf: Table[Cell, Symbol]
  var cellOf: seq[Cell]
  var texts: seq[seq[Symbol]]
  for id in ids:
    var text: seq[Symbol]
    for b in rides.getOrDefault(id):
      if b.cell notin symbolOf:
        symbolOf[b.cell] = Symbol(cellOf.len)
        cellOf.add b.cell
      text.add symbolOf.getOrDefault(b.cell)
    texts.add text
  for c in maximalCommon(texts, ladder):
    let cells = texts[c.text][c.first ..< c.first + c.len].mapIt(cellOf[it])
    let m = lengthM(cells)
    if m >= minLengthM:
      result.add Candidate(cells: cells, rides: c.count, lengthM: m)
  result.add lapsIn(result, rides).filterIt(it.lengthM >= minLengthM)

func areNearInLength*(a, b: float): bool =
  ## Whether two lengths are near enough for the paths to be about the same.
  max(a, b) <= longerLimit * min(a, b)

func chosenOf*(rides: Ridden): seq[Candidate] =
  ## The candidates chosen to be segments, the best first: taken in order of rides × length (then by their cells, so
  ## that the choice is the same whatever the order of the rides), each unless it is about the same as one chosen
  ## before.  A candidate is chosen whole or not at all.
  var order = candidatesOf(rides)
  order.sort(
    proc(x, y: Candidate): int =
      result = cmp(float(y.rides) * y.lengthM, float(x.rides) * x.lengthM)
      if result == 0:
        result = cmp(keyOf(x.cells), keyOf(y.cells))
  )
  var chosen: seq[Candidate]
  var sizes: seq[int] # (of each chosen, how many steps it has, each counted once)
  var having: Table[Step, seq[int]] # (those chosen with the step, by their place)
  for c in order:
    let steps = c.cells.stepsOf
    var common: CountTable[int]
    for s in steps:
      for k in having.getOrDefault(s):
        common.inc k
    var same = false # (about the same as one chosen before)
    for k, n in common:
      if float(n) > commonLimit * float(min(steps.len, sizes[k])) and
          areNearInLength(c.lengthM, chosen[k].lengthM):
        same = true
    if not same:
      for s in steps:
        having.mgetOrPut(s, @[]).add chosen.len
      sizes.add steps.len
      chosen.add c
  chosen

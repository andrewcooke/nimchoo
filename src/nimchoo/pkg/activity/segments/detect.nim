## Finding the stretches of road ridden often, from the cells the rides went through (`route_cell`).  Pure.
##
## The cells are coarsened to `bits` (200 m across), and each ride becomes the list of coarse cells it went through, one
## visit each (consecutive visits to one cell made one).  A step is a move from one cell to the next; the steps that at
## least `minRides` rides made are kept (a limit the caller gives: `ladder`), but for a branch weaker than `branchShare` of the busiest way out of its cell or
## into the next (a track along the edge of a cell jitters between the two: such a step is noise, not a road).  The kept
## steps are joined into chains wherever a cell has one way in and one way on (the way straight back, a road ridden both
## ways, does not count: else every cell of such a road would be a junction); a chain ends at a junction, or where the
## rides thin out.
##
## The candidates are the paths of cells ridden whole by many rides: maximal at a limit of the `ladder` (`automaton`),
## 500 m or more.  They are chosen best first (rides × length), whole, each unless much of it was chosen already: the
## same rides give the same choice, whatever their order.
##
## A pass is one ride's run through a whole chain, cell after cell: it gives where the segment's route is cut (from where
## the ride leaves the chain's first cell to where it enters its last, so that the gates are out of the junctions at its
## ends), and its leads, the ride through the end cells, where the roads that cross at the ends are looked for.

import std/[algorithm, sequtils, sets, strutils, tables]
import ../../../core/ids
import ../../library/geo/[cells, geo]
import ./automaton

{.push raises: [].}

const
  bits* = 1 ## coarsening of the cells: 200 m across
  ladder* = [20, 10, 5, 3]
    ## the limits of rides segments are found with, a pass each, the strongest first: a road ridden often is found whole
    ## before a lower limit lets in the branches that would cut it, and each pass adds roads the ones before did not
  minLengthM* = 500.0 ## a segment shorter than this is not made
  takenLimit = 0.2
    ## a candidate is not chosen if more than this share of its steps are steps of one chosen before
  branchShare = 0.3
    ## a step weaker than this share of the busiest way out of its cell, or into the next, is noise

type
  Visit* = tuple[activity: ActivityId, cell: Cell, tIn, tOut: int64]
    ## a ride in a cell (`route_cell`)

  Block* = object
    ## a ride's visit to a coarse cell (its visits to the fine cells in it, one after another)
    cell*: Cell ## coarse
    tIn*, tOut*: int64
    fine*: int ## how many fine visits it was made of

  Ridden* = Table[ActivityId, seq[Block]] ## the rides as blocks

  Chain* = seq[Cell] ## coarse cells, in the order they are ridden

  Pass* = object ## one ride's run through a whole chain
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

func stepCounts(rides: Ridden): Table[Step, int] =
  ## How many rides made each step.
  for blocks in rides.values:
    var seen: HashSet[Step]
    for i in 1 ..< blocks.len:
      seen.incl (blocks[i - 1].cell, blocks[i].cell)
    for s in seen:
      result.mgetOrPut(s, 0) += 1

func chainsOf*(rides: Ridden, minRides: int): seq[Chain] =
  ## The chains of the steps ridden by at least `minRides` rides, in a fixed order.
  let counts = stepCounts(rides)
  var bestOut, bestIn: Table[Cell, int]
  for s, n in counts:
    if n >= minRides:
      bestOut[s.a] = max(bestOut.getOrDefault(s.a), n)
      bestIn[s.b] = max(bestIn.getOrDefault(s.b), n)
  var steps: seq[Step]
  for s, n in counts:
    if n >= minRides and float(n) >= branchShare * float(bestOut.getOrDefault(s.a)) and
        float(n) >= branchShare * float(bestIn.getOrDefault(s.b)):
      steps.add s
  steps.sort(
    proc(x, y: Step): int =
      cmp((int64(x.a), int64(x.b)), (int64(y.a), int64(y.b)))
  )
  var outs, ins: Table[Cell, seq[Cell]]
  for s in steps:
    outs.mgetOrPut(s.a, @[]).add s.b
    ins.mgetOrPut(s.b, @[]).add s.a

  func onward(p, c: Cell): Cell =
    ## The one way on from `c`, come from `p`, if `c` is no junction; `c` itself if it is.
    let ways = outs.getOrDefault(c).filterIt(it != p)
    if ways.len != 1:
      return c
    let from0 = ins.getOrDefault(c).filterIt(it != ways[0])
    if from0 == @[p]:
      ways[0]
    else:
      c

  var used: HashSet[Step]
  for s in steps:
    # a chain starts at a step that does not carry on from another
    if ins.getOrDefault(s.a).anyIt(onward(it, s.a) == s.b) or s in used:
      continue
    var chain = @[s.a, s.b]
    used.incl s
    while true:
      let next = onward(chain[^2], chain[^1])
      if next == chain[^1] or (chain[^1], next) in used:
        break
      used.incl (chain[^1], next)
      chain.add next
    result.add chain

func keyOf*(c: Chain): string =
  ## The chain as text, to know it again.
  c.mapIt($int64(it)).join(",")

func lengthM*(c: Chain): float =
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

func passesOf*(c: Chain, rides: Ridden, starts: Starts): seq[Pass] =
  ## The runs of the rides through the whole chain, by ride and time.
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
  cells*: Chain
  rides*: int ## how many rides went along the whole of it
  lengthM*: float

func candidatesOf(rides: Ridden): seq[Candidate] =
  ## The paths of 500 m or more that are maximal at a limit of the `ladder`: ridden whole by at least that many rides,
  ## and no path one cell longer is.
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

func chosenOf*(rides: Ridden): seq[Candidate] =
  ## The candidates chosen to be segments, the best first: taken in order of rides × length (then by their cells, so
  ## that the choice is the same whatever the order of the rides), each unless more than `takenLimit` of its steps are
  ## steps of one chosen before.  A candidate is chosen whole or not at all.
  var order = candidatesOf(rides)
  order.sort(
    proc(x, y: Candidate): int =
      result = cmp(float(y.rides) * y.lengthM, float(x.rides) * x.lengthM)
      if result == 0:
        result = cmp(keyOf(x.cells), keyOf(y.cells))
  )
  var taken: HashSet[Step]
  for c in order:
    var steps: seq[Step]
    for i in 1 ..< c.cells.len:
      steps.add (c.cells[i - 1], c.cells[i])
    if float(steps.countIt(it in taken)) <= takenLimit * float(steps.len):
      for st in steps:
        taken.incl st
      result.add c

## The profile of an effort on a sector, as a picture over the efforts on it: of the effort whose row the cursor is on, and
## with none of the one the others are compared with (that of the ride the summary was opened from, else the fastest).
## Every effort is drawn in the same frame, to the same scale (`drawing.sectorScale`), so that where one differs is seen
## as the cursor goes from row to row: the road is the same, so it is the ride's heights or its way that do.  Under it, if
## there is another to compare, how far ahead of that one it was, or behind, at each place (`gap.nim`).  Pure.

import std/[options, sequtils]
import ../../library/ui/laidout
import ../altitude/[drawing, profile]
import ./gap

{.push raises: [].}

const mostRows = 24
  ## the most rows a profile takes, however high the window (or printed): a climb of 1,000m would take fifty

type Pass* = object ## an effort, as it was ridden
  at*: float ## when it began (Unix seconds), as its row says (`laidout.Extent`)
  elev*: seq[float]
    ## the altitude at each step of `profile.stepM` from its start, NaN where there is none
  way*: Way ## where it was at each of them, and when

func passIn*(profiles: seq[Profile], e: Extent): Option[Pass] =
  ## The part of a ride ridden in the extent; none without a height, or shorter than two steps.
  var pass = Pass(at: e.start)
  for p in profiles:
    for i, t in p.t:
      if t >= e.start and t <= e.finish:
        pass.elev.add p.elev[i]
        pass.way.lon.add p.lon[i]
        pass.way.lat.add p.lat[i]
        pass.way.t.add t - e.start
  if pass.elev.len >= 2 and pass.elev.heights.isSome:
    result = some(pass)

func frameOf*(passes: seq[Pass]): Frame =
  ## What all the efforts (one at least) are in.
  let heights = passes.mapIt(it.elev.heights.get)
  Frame(
    heights: heights.mapIt(it.a).min .. heights.mapIt(it.b).max,
    length: stepM * float(passes.mapIt(it.elev.len).max - 1),
  )

func effortPicture*(passes: seq[Pass], reference: int, rows: int): Picture =
  ## The efforts (one at least) in `rows` lines at most, the one chosen by the time of its row, `reference` with none.  An
  ## effort chosen that is not among them (its ride has no heights) is blank lines.
  let frame = passes.frameOf
  let under = (if passes.len > 1: gapRows else: 0)
  let scale = sectorScale.fitted(frame.heights, min(rows, mostRows) - axisRows - under)
  let profileRows = rowsOf(frame.heights, scale.up)
  let (columns, gutter) = (frame.columns(scale), frame.gutter(scale))
  var gaps: seq[seq[float]]
  var seconds: GapScale
  if passes.len > 1:
    let every = int(scale.along / stepM)
    gaps = passes.mapIt(it.way.gapTo(passes[reference].way, every))
    seconds = gapScale(toSeq(0 .. gaps.high).filterIt(it != reference).mapIt(gaps[it]))
  result = proc(chosen: Option[Extent], room: int): Pictured =
    let at = (if chosen.isSome: chosen.get.start else: passes[reference].at)
    var (elev, gap) = (@[NaN], newSeq[float]())
    for k, p in passes:
      if p.at == at:
        elev = p.elev
        if gaps.len > 0:
          gap = gaps[k]
    result = drawnIn(elev, stepM, frame, scale, profileRows)
    if gaps.len > 0:
      result.lines.add gapLines(gap, seconds, columns, gutter)

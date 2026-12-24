## The profile of an effort on a sector, as a picture over the efforts on it: of the effort whose row the cursor is on, and
## with none of the one the others are compared with (that of the ride the summary was opened from, else the fastest).
## Every effort is drawn in the same frame, to the same scale (`drawing.sectorScale`), so that where one differs is seen
## as the cursor goes from row to row: the road is the same, so it is the ride's heights or its way that do.  Pure.

import std/[options, sequtils]
import ../../library/ui/laidout
import ../altitude/[drawing, profile]

{.push raises: [].}

const mostRows = 24
  ## the most rows a profile takes, however high the window (or printed): a climb of 1,000m would take fifty

type Pass* = object ## an effort, as it was ridden
  at*: float ## when it began (Unix seconds), as its row says (`laidout.Extent`)
  elev*: seq[float]
    ## the altitude at each step of `profile.stepM` from its start, NaN where there is none

func passIn*(profiles: seq[Profile], e: Extent): Option[Pass] =
  ## The part of a ride ridden in the extent; none without a height, or shorter than two steps.
  var pass = Pass(at: e.start)
  for p in profiles:
    for i, t in p.t:
      if t >= e.start and t <= e.finish:
        pass.elev.add p.elev[i]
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
  let scale = sectorScale.fitted(frame.heights, min(rows, mostRows) - axisRows)
  let profileRows = rowsOf(frame.heights, scale.up)
  result = proc(chosen: Option[Extent], columns: int): Pictured =
    let at = (if chosen.isSome: chosen.get.start else: passes[reference].at)
    for p in passes:
      if p.at == at:
        return drawnIn(p.elev, stepM, frame, scale, profileRows)
    drawnIn(@[NaN], stepM, frame, scale, profileRows)

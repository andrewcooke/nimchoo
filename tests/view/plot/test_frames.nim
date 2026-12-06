## What the frames of a plot share (view/plot/frames.nim): a line over one thing's time breaks at its gaps.

import std/[math, unittest]
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/view/plot/frames

func shape(points: seq[Point]): seq[string] =
  ## each point as its time, or "|" where the line breaks
  for (t, v) in points:
    result.add(
      if v.isNaN:
        "|"
      else:
        $t
    )

suite "plot: a line broken at the gaps":
  test "a NaN between two points with a gap between them, and nowhere else":
    let points = @[
      (1'i64, 1.0),
      (2'i64, 1.0),
      (10'i64, 1.0),
      (11'i64, 1.0),
      (20'i64, 1.0),
      (21'i64, 1.0),
      (30'i64, 1.0),
      (31'i64, 1.0),
      (40'i64, 1.0),
    ]
    let gaps: seq[TimeGap] = @[(2'i64, 10'i64), (11'i64, 20'i64), (21'i64, 30'i64)]
    check shape(breakAt(points, gaps)) ==
      @["1", "2", "|", "10", "11", "|", "20", "21", "|", "30", "31", "40"]
    check shape(breakAt(points, @[])) ==
      @["1", "2", "10", "11", "20", "21", "30", "31", "40"]
    check breakAt(@[], gaps).len == 0

  test "a gap that starts or ends between two points breaks the line between them":
    let points = @[(0'i64, 1.0), (10'i64, 1.0), (20'i64, 1.0)]
    check shape(breakAt(points, @[(5'i64, 15'i64)])) == @["0", "|", "10", "|", "20"]
    check shape(breakAt(points, @[(12'i64, 14'i64)])) == @["0", "10", "|", "20"]

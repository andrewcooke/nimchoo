## The altitude of an activity on a plot (altitude/plotframe.nim).

import std/[sequtils, unittest]
import nimchoo/core/[extension, ids]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/plot/frames
from nimchoo/registry import extensions
import ../../support/climbdata

suite "altitude: the frame of an activity":
  test "the ride's altitude in full, the device's and the terrain's faint with one ride only; nothing without the terrain":
    let s = fresh("activity-altitude")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0))
    s.addRide("default", "b", 50_000, 5.0, eastbound(5.0), withTerrain = false)
    var altitude: PlotFrame
    for f in extensions.get(plotFramePoint):
      if f.subject == "activity" and f.name == "altitude":
        altitude = f
    check altitude.lines.mapIt((it.series, it.alone, it.opacity < 1.0)) ==
      @[("device", true, true), ("terrain", true, true)]
    let made = altitude.makeActivity(s, ActivityId(1))
    check made.series.mapIt(it.name) == @["default", "device", "terrain"]
    let n = eastbound(5.0).len
    check made.series.allIt(it.points.len == n)
    for i in 0 ..< n: # (the terrain here is the road itself, so all three agree)
      check abs(made.series[0].points[i][1] - made.series[2].points[i][1]) < 0.25
      check abs(made.series[1].points[i][1] - made.series[2].points[i][1]) < 0.25
    check altitude.makeActivity(s, ActivityId(2)).series.len == 0

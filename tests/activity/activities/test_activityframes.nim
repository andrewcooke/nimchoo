import std/[math, options, sequtils, unittest]
import nimchoo/core/[extension, ids]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/importer/stretch
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/activities/activityframes
import nimchoo/pkg/activity/tags/tag
import nimchoo/pkg/view/plot/frames
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[arrays, climbdata, env, rideworld]

func shape(points: seq[Point]): seq[string] =
  ## each point as its time, or "|" where the line breaks
  for (t, v) in points:
    result.add(
      if v.isNaN:
        "|"
      else:
        $t
    )

suite "activity: the frames of one activity":
  test "a line breaks across a manual stop, a car and a pause; not at a GPS error":
    func brk(a, b: int64, kind: BreakKind): Break =
      Break(startT: UnixTime(a), endT: UnixTime(b), kind: kind)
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
    let breaks = @[
      brk(2, 10, bkPause),
      brk(11, 20, bkManual),
      brk(21, 30, bkCarried),
      brk(30, 31, bkError),
    ]
    check shape(breakAt(points, breaks)) ==
      @["1", "2", "|", "10", "11", "|", "20", "21", "|", "30", "31", "40"]
    check shape(breakAt(points, @[])) ==
      @["1", "2", "10", "11", "20", "21", "30", "31", "40"]
    check breakAt(@[], breaks).len == 0

  test "the speed is drawn in km/h and the distance in km; the others in their own units":
    check shownAs(rdSpeed) == ("km/h", 3.6)
    check shownAs(rdDistance) == ("km", 0.001)
    check shownAs(rdHeartRate) == ("bpm", 1.0)

  test "a frame's name is the channel's as one word":
    check frameName(rdHeartRate) == "heartrate"
    check frameName(rdDistance) == "distance"

suite "activity: cadence, and a run's steps":
  test "a ride's cadence is in rpm and it has no steps; a run's is drawn only as steps, twice as many":
    let w = world("activity-steps", ride = "2018-03-04-qdp.fit") # (one with cadence)
    let s = openSession(w.db, allFragments, access = allAccess)
    defer:
      s.close()
      useTestCache()
    let id = ActivityId(s.db.scalar(int64, "select id from activity"))
    var cadence, steps: PlotFrame
    for f in extensions.get(plotFramePoint):
      if f.subject == "activity" and f.name == "cadence":
        cadence = f
      if f.subject == "activity" and f.name == "steps":
        steps = f
    check cadence.unit == "rpm" and steps.unit == "steps/min"
    func values(d: PlotData, only = ""): seq[float] =
      for x in d.series:
        if only.len == 0 or x.name == only:
          for (t, v) in x.points:
            if not v.isNaN and v > 0:
              result.add v
    let rpm = values(cadence.makeActivity(s, id))
    check rpm.len > 0 and values(steps.makeActivity(s, id)).len == 0
    check cadence.makeActivity(s, id).series.allIt(it.name != "device")
      # (a ride's cadence is not corrected: a pedal sensor does not double)
    discard s.db.addTags(ActivityId(id), [parseTag("sport:running").tag.get])
      # (as an import gives it)
    check values(cadence.makeActivity(s, id)).len == 0
    let made = steps.makeActivity(s, id)
    check values(made, "device") == rpm.mapIt(it * 2)
      # (what the device recorded, doubled into steps)
    let shown = values(made, "default")
    check shown.len == rpm.len
    for i in 0 ..< rpm.len:
      # (each reading as recorded, or halved where it was taken as doubled)
      check shown[i] == rpm[i] * 2 or shown[i] == rpm[i]

  test "a walk's cadence is steps too":
    let w = world("activity-walk-steps", ride = "2018-03-04-qdp.fit")
    let s = openSession(w.db, allFragments, access = allAccess)
    defer:
      s.close()
      useTestCache()
    let id = ActivityId(s.db.scalar(int64, "select id from activity"))
    discard s.db.addTags(id, [parseTag("sport:walking").tag.get])
    var steps: PlotFrame
    for f in extensions.get(plotFramePoint):
      if f.subject == "activity" and f.name == "steps":
        steps = f
    check steps.makeActivity(s, id).series.len > 0

suite "activity: the altitude":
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

suite "activity: the zeros of a cadence":
  test "the zeros are a lighter line of their own, each line broken where the other has its readings":
    let s = fresh("activity-cadence-zeros")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0))
    let rpm = [90, 92, 0, 0, 88, 0, 91]
    var rows: seq[(UnixTime, float)]
    for i, v in rpm:
      rows.add (UnixTime(1000 + i), float(v))
    s.db.putSeries(1, rdCadence, rows)
    var cadence: PlotFrame
    for f in extensions.get(plotFramePoint):
      if f.subject == "activity" and f.name == "cadence":
        cadence = f
    check cadence.lines.mapIt((it.series, it.alone, it.opacity < 1.0)) ==
      @[("zero", false, true)]
    let made = cadence.makeActivity(s, ActivityId(1))
    check made.series.mapIt(it.name) == @["default", "zero"]
    func shown(p: seq[Point]): seq[string] =
      for (t, v) in p:
        result.add(
          if v.isNaN:
            "|"
          else:
            $int(v)
        )
    check shown(made.series[0].points) == @["90", "92", "|", "88", "|", "91"]
    check shown(made.series[1].points) == @["0", "0", "|", "0", "|"]

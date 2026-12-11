import std/[math, options, sequtils, unittest]
import nimchoo/core/[extension, ids]
import nimchoo/pkg/library/readings/[believed, readings]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/series/stored
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/activity/activities/activityframes
import nimchoo/pkg/activity/tags/tag
import nimchoo/pkg/view/plot/frames
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[arrays, climbdata, env, rideworld]

suite "activity: the frames of one activity":
  test "a line breaks at a manual stop, a car and a pause; not at a GPS error":
    let s = fresh("activity-gaps")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0))
    for (a, b, kind) in [
      (1010, 1020, "pause"),
      (1030, 1040, "manual"),
      (1050, 1060, "carried"),
      (1070, 1071, "error"),
    ]:
      s.db.execute(
        "insert into ride_break(activity_id, start_epoch, end_epoch, kind) values (1, :a, :b, :kind)",
        a = a,
        b = b,
        kind = kind,
      )
    var activity: Subject
    for x in extensions.get(subjectPoint):
      if x.name == "activity":
        activity = x
    check activity.gaps.get()(s, 1) ==
      @[(1010'i64, 1020'i64), (1030'i64, 1040'i64), (1050'i64, 1060'i64)]

  test "the speed is drawn in kmh and the distance in km; the others in their own units":
    check shownAs(rdSpeed) == ("kmh", 3.6)
    check shownAs(rdDistance) == ("km", 0.001)
    check shownAs(rdHeartRate) == ("bpm", 1.0)

  test "a frame's name is the reading's as one word":
    check frameName(rdHeartRate) == "heartrate"
    check frameName(rdDistance) == "distance"

suite "activity: the readings drawn as believed":
  test "the heart rate and the speed are drawn as the figures count them (readings/believed), not as recorded":
    let w = world("activity-believed", ride = "2018-03-04-qdp.fit")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
      useTestCache()
    let id = ActivityId(s.db.scalar(int64, "select id from activity"))
    for (name, reading) in [("heartrate", rdHeartRate), ("speed", rdSpeed)]:
      var frame: PlotFrame
      for f in extensions.get(plotFramePoint):
        if f.subject == "activity" and f.name == name:
          frame = f
      var recorded = readSeries(s.db, id, reading)
      recorded[recorded.len div 2][1] += 100.0 # (a spike: 100 bpm, 360 km/h)
      s.db.execute(
        "delete from series where activity_id = :id and reading = :reading",
        id = id,
        reading = readingSpecs[reading].name,
      )
      s.db.putSeries(int64(id), reading, recorded)
      let drawn = frame.makeActivity(s, id).series.mapIt(it.points).concat
      let factor = shownAs(reading).factor
      let wanted = believed(reading, recorded).mapIt((int64(it[0]), it[1] * factor))
      check drawn == wanted and drawn.len < recorded.len

suite "activity: cadence, and a run's steps":
  test "a ride's cadence is in rpm and it has no steps; a run's is drawn only as steps, twice as many":
    let w = world("activity-steps", ride = "2018-03-04-qdp.fit") # (one with cadence)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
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
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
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

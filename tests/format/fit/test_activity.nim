import std/[options, os, sequtils, strutils, tables, unittest]
import nimchoo/core/errors
import nimchoo/pkg/library/bytes/bytes
import nimchoo/pkg/library/lookup/lookup
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/ride/[activity, coord, finish, recording, sport, stretch]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/format/fit/[activity, load, model, reader, records, time]
import ../../support/[choochoo, fitbuilder, rides]

const
  profilePath = sdkProfile
  ride = testSource / "personal/2018-08-27-rec.fit"
  multisport = testSource / "python-fitparse/" & "activity-large-fenxi2-multisport.fit"
  base = 900_000_000 ## a FIT time (2018)
  unixBase = UnixTime(int64(base) + 631_065_600'i64)
  north45 = 536_870_912 ## 45 degrees in semicircles (2^29)
  west90 = -1_073_741_824 ## -90 degrees (-2^30)

let p = loadProfile(profilePath)

# --- messages for hand-built files

let recordDefn =
  defn(0, 20, @[(253, 4, uint32T), (0, 4, sint32T), (1, 4, sint32T), (78, 4, uint32T)])
let bareDefn = defn(3, 20, @[(253, 4, uint32T)]) # a record with no position
let sessionDefn = defn(
  1,
  18,
  @[
    (253, 4, uint32T),
    (2, 4, uint32T),
    (5, 1, enumT),
    (6, 1, enumT),
    (7, 4, uint32T),
    (8, 4, uint32T),
    (9, 4, uint32T),
    (11, 2, uint16T),
  ],
)

func at(t: int, lat = north45, lon = west90, alt = 3500): seq[byte] =
  ## A record at FIT time `t` (altitude 3500 is 200 m).
  b(0) & le32(t) & le32(lat) & le32(lon) & le32(alt)

func bare(t: int): seq[byte] =
  b(3) & le32(t)

func session(start, finish: int, sport = 2, sub = 0): seq[byte] =
  ## A session: cycling, generic by default; 2 s elapsed and timer, 10 m, 5 kcal.
  b(1) & le32(finish) & le32(start) & b(sport, sub) & le32(2000) & le32(2000) &
    le32(1000) & le16(5)

proc activities(body: seq[byte]): (seq[ActivityData], seq[Warning]) =
  var ws: seq[Warning]
  let a = readActivities(p, fitFile(body), ws)
  (a, ws)

func kinds(ws: seq[Warning]): seq[WarningKind] =
  ws.mapIt(it.kind)

suite "activities: a session and its coordinates":
  test "summary and coordinates":
    let body =
      recordDefn & at(base) & at(base + 1) & at(base + 2) & sessionDefn &
      session(base, base + 2)
    let (a, ws) = activities(body)
    check ws.len == 0
    check a.len == 1
    check a[0].session == 0
    check a[0].startT == unixBase
    check a[0].endT == unixBase + 2
    check a[0].sport == some("cycling") and a[0].subSport.isNone
      # (FIT's "generic": not said)
    check a[0].distanceM == some(0.0)
      # (not the session's 10 m: the records hold no distance, and their positions are all one place)
    check a[0].coords.mapIt(it.t) == @[unixBase, unixBase + 1, unixBase + 2]
    check a[0].coords[0].lat == 45.0
    check a[0].coords[0].lon == -90.0
    check a[0].samples[rdAltitude][0].v == 200.0

  test "a record without a position makes no coordinate":
    let body =
      bareDefn & bare(base) & bare(base + 1) & recordDefn & at(base + 2) & sessionDefn &
      session(base, base + 2)
    let (a, _) = activities(body)
    check a[0].coords.mapIt(it.t) == @[unixBase + 2]

  test "an activity with no positions at all":
    let (a, ws) = activities(
      bareDefn & bare(base) & bare(base + 1) & sessionDefn & session(base, base + 1)
    )
    check a.len == 1
    check a[0].coords.len == 0
    check ws.len == 0

suite "activities: the zone a ride was in":
  let activityDefn = defn(2, 34, @[(253, 4, uint32T), (5, 4, uint32T)])
  func activityMessage(t, local: int64): seq[byte] =
    b(2) & le32(t) & le32(local)

  test "the activity message's local time less its time; none if it is not there or not a zone of the Earth":
    let body = sessionDefn & session(base, base + 2)
    check activities(body)[0][0].utcOffsetS.isNone
    let chile =
      activities(body & activityDefn & activityMessage(base + 2, base + 2 - 3 * 3600))
    check chile[0][0].utcOffsetS == some(-3 * 3600)
    let india =
      activities(body & activityDefn & activityMessage(base + 2, base + 2 + 19800))
    check india[0][0].utcOffsetS == some(19800)
    for wrong in [base + 2 + 15 * 3600, 0xFFFF_FFFF'i64]:
      check activities(body & activityDefn & activityMessage(base + 2, wrong))[0][0].utcOffsetS.isNone
  test "a real file: Santiago in winter, three hours behind":
    var ws: seq[Warning]
    check readActivities(p, readBytes(ride), ws)[0].utcOffsetS == some(-3 * 3600)

suite "activities: what recorded them":
  let fileIdDefn = defn(4, 0, @[(0, 1, enumT), (1, 2, uint16T), (2, 2, uint16T)])
  func fileId(maker, product: int): seq[byte] =
    b(4) & b(4) & le16(maker) & le16(product) # (type 4: an activity)
  let deviceDefn = defn(5, 23, @[(25, 1, enumT), (1, 1, uint8T)])
  func device(source, kind: int): seq[byte] =
    b(5) & b(source) & b(kind)

  proc devices(body: seq[byte]): Devices =
    activities(sessionDefn & session(base, base + 2) & body)[0][0].devices

  test "the head unit: its product as the profile names it, else its maker and number":
    check devices(fileIdDefn & fileId(1, 3558)).unit == some("edge_130_plus")
    check devices(fileIdDefn & fileId(1, 65000)).unit == some("garmin-65000")
    check devices(@[]).unit.isNone
  test "the ANT+ sensors, each kind once, in order of name; the unit's own not":
    let d = devices(
      deviceDefn & device(1, 123) & device(1, 120) & device(5, 4) & device(1, 123)
        # (speed, heart rate; the unit itself; the speed again, at the end)
    )
    check d.sensors == @["bike_speed", "heart_rate"]
    check devices(deviceDefn & device(3, 2)).sensors.len == 0
      # (Bluetooth: the profile names no kinds of it)
  test "a real file: a watch, with a cadence, a speed and a heart rate sensor":
    var ws: seq[Warning]
    let d =
      readActivities(p, readBytes(testSource / "personal/2016-07-19-mpu-s-z2.fit"), ws)[
        0
      ].devices
    check d.unit == some("fr230")
    check d.sensors == @["bike_cadence", "bike_speed", "heart_rate"]

suite "activities: a session cut at a break of more than 12 hours":
  const t0 = 1_000_000
  func at(t: int): UnixTime =
    UnixTime(t0 + t)

  func activity(gap: int): ActivityData =
    ## Riding from 0 to 100, a break of `gap` s, riding for 100 s more, with a pause in each part.
    let resume = 100 + gap
    result = ActivityData(
      startT: at(0),
      endT: at(resume + 100),
      riding: Span(startT: at(0), endT: at(resume + 100)),
      breaks: @[
        Break(startT: at(40), endT: at(50), kind: bkPause),
        Break(startT: at(100), endT: at(resume), kind: bkManual),
        Break(startT: at(resume + 40), endT: at(resume + 50), kind: bkPause),
      ],
    )
    for t in [0, 100, resume, resume + 100]:
      result.coords.add Coord(t: at(t), lon: -90.0, lat: -45.0)
      result.samples[rdDistance].add Sample(t: at(t), v: float(t))

  test "the parts: their times, positions, samples and breaks; the long break in neither":
    let p = parts(activity(splitS + 1))
    check p.len == 2
    check p.mapIt(it.part) == @[0, 1]
    check (p[0].startT, p[0].endT, p[0].riding.endT) == (at(0), at(100), at(100))
    check (p[1].startT, p[1].riding.startT) == (at(splitS + 101), at(splitS + 101))
    check p[0].coords.len == 2 and p[1].coords.len == 2
    check p[0].samples[rdDistance].len == 2 and p[1].samples[rdDistance].len == 2
    check p[0].breaks.mapIt(it.startT) == @[at(40)]
    check p[1].breaks.mapIt(it.startT) == @[at(splitS + 141)]
  test "a break of 12 hours exactly, or less, cuts nothing":
    check parts(activity(splitS)).len == 1
    check parts(activity(3600)).len == 1

suite "activities: real files":
  test "a ride":
    var ws: seq[Warning]
    let a = readActivities(p, readBytes(ride), ws)
    check a.len == 1
    check ws.len == 0
    check a[0].sport == some("cycling") and a[0].subSport.isNone
      # (FIT's "generic": not said)
    check a[0].startT == UnixTime(1535373814) # 2018-08-27T12:43:34Z
    check a[0].coords.len == 2099
    check abs(a[0].coords[0].lat - (-398821890.0 * 180.0 / 2147483648.0)) < 1e-9
    check a[0].coords[0].t == a[0].startT
    check abs(a[0].distanceM.get - 11978.11) < 0.01 * 11978.11
      # (the device's own field, summed: within 1% of the session's total)
    check a[0].samples[rdAltitude].len == 0 # this device recorded no altitude

  test "a multisport file: every position goes to exactly one session":
    var ws: seq[Warning]
    let a = readActivities(p, readBytes(multisport), ws)
    check a.len == 7
    var n = 0 # records with a position, counted again
    var r = initReader(p, readBytes(multisport))
    for rec in r.records(p):
      if rec.name == "record" and rec.timestamp.isSome and
          rec.timestamp.get >= minCalendarFit and rec.field("position_lat").isSome and
          rec.field("position_long").isSome:
        inc n
    var total = 0
    for k, s in a:
      total += s.coords.len
      if s.coords.len > 0:
        check s.coords[0].t >= s.startT or k == 0
        if k + 1 < a.len:
          check s.coords[^1].t < a[k + 1].startT
    check total + ws.filterIt(it.kind == wkDuplicateTime).len == n

# --- segments

let timerDefn = defn(4, 21, @[(253, 4, uint32T), (0, 1, enumT), (1, 1, enumT)])

func timer(t: int, kind: int): seq[byte] =
  ## A timer event at FIT time `t`; kind 0 is a start, 1 a stop, 4 a stop_all.
  b(4) & le32(t) & b(0, kind)
const metre = 107 ## semicircles in a metre of latitude (2^31 / 180 degrees / 111 km)

func sp(a, b: UnixTime): Span =
  Span(startT: a, endT: b)

let timerTDefn =
  defn(5, 21, @[(253, 4, uint32T), (0, 1, enumT), (1, 1, enumT), (3, 1, enumT)])

func timerT(t: int, kind: int, trigger: int): seq[byte] =
  ## A timer event with its trigger; kind 0 is a start, 4 a stop_all; trigger 0 is
  ## manual, 1 auto.
  b(5) & le32(t) & b(0, kind, trigger)

func pos(t, metres: int): seq[byte] =
  at(t, lat = north45 + metres * metre)

proc stretchesOf(body: seq[byte]): seq[Span] =
  let (a, _) = activities(body)
  a[0].stretches

suite "segments: stretches in files":
  # two timer segments, [base, base+10] and [base+50, base+70], with a gap of 40 s
  proc twoSegments(
      restartTrigger, metresMoved: int, gap = 40, stopTrigger = 1
  ): seq[byte] =
    let t2 = base + 10 + gap
    recordDefn & pos(base, 0) & pos(base + 10, 10) & pos(t2 + 10, 10 + metresMoved) &
      pos(t2 + 20, 20 + metresMoved) & timerTDefn & timerT(base, 0, 1) &
      timerT(base + 10, 4, stopTrigger) & timerT(t2, 0, restartTrigger) &
      timerT(t2 + 20, 4, 1) & sessionDefn & session(base, t2 + 20)

  test "an auto-pause where the rider stayed is one stretch":
    check stretchesOf(twoSegments(1, 5)) == @[sp(unixBase, unixBase + 70)]

  test "stopped by the device and restarted by hand: one stretch":
    check stretchesOf(twoSegments(0, 5)).len == 1

  test "stopped by hand: two stretches, even if the rider did not move":
    check stretchesOf(twoSegments(0, 0, stopTrigger = 0)).len == 2
    check stretchesOf(twoSegments(1, 0, stopTrigger = 0)).len == 2

  test "an auto-pause in which the rider moved 500 m: two stretches":
    check stretchesOf(twoSegments(1, 500)).len == 2

  test "a short pause at riding speed (200 m in 20 s) is one stretch":
    check stretchesOf(twoSegments(1, 200, gap = 20)).len == 1

  test "a short pause at the speed of a car (600 m in 20 s) is two":
    check stretchesOf(twoSegments(1, 600, gap = 20)).len == 2

  # a crash: the timer is running, the records stop, the device comes back (`power_up`, with the timer stopped) and the
  # rider starts it by hand
  proc crash(metresMoved: int): seq[byte] =
    recordDefn & pos(base, 0) & pos(base + 10, 10) & pos(base + 50, 10 + metresMoved) &
      pos(base + 70, 20 + metresMoved) & timerTDefn & timerT(base, 0, 1) & timerDefn &
      b(4) & le32(base + 20) & b(6, 4) & timerTDefn & timerT(base + 50, 0, 1) &
      timerT(base + 70, 4, 1) & sessionDefn & session(base, base + 70)

  test "a crash where the rider stayed: a pause from the power event to the restart, one stretch":
    let (a, _) = activities(crash(5))
    check a[0].breaks.mapIt((it.kind, it.startT, it.endT)) ==
      @[(bkPause, unixBase + 20, unixBase + 50)]
    check stretchesOf(crash(5)).len == 1

  test "a crash where the rider rode on while the device was off: carried, two stretches":
    check stretchesOf(crash(900)).len == 2

  test "a trigger the file does not give: two stretches, as before":
    let body =
      recordDefn & pos(base, 0) & pos(base + 10, 0) & pos(base + 60, 0) &
      pos(base + 70, 0) & timerDefn & timer(base, 0) & timer(base + 10, 4) &
      timer(base + 50, 0) & timer(base + 70, 4) & sessionDefn & session(base, base + 70)
    check stretchesOf(body).len == 2

suite "segments: in files":
  test "segments from the events of a file":
    let body =
      recordDefn & at(base) & at(base + 1) & at(base + 5) & at(base + 6) & timerDefn &
      timer(base, 0) & timer(base + 1, 4) & timer(base + 5, 0) & timer(base + 6, 4) &
      sessionDefn & session(base, base + 6)
    let (a, ws) = activities(body)
    check a[0].stretches == @[
      sp(unixBase, unixBase + 1), sp(unixBase + 5, unixBase + 6)
    ]
    check ws.len == 0

  test "no timer events: one segment for the session":
    let (a, _) = activities(
      recordDefn & at(base) & at(base + 2) & sessionDefn & session(base, base + 2)
    )
    check a[0].stretches == @[sp(unixBase, unixBase + 2)]

  test "a coordinate outside every segment extends the nearest, with a warning":
    # a record one second after the last stop and one in the middle of a pause
    let body =
      recordDefn & at(base) & at(base + 3) & at(base + 9) & timerDefn & timer(base, 0) &
      timer(base + 2, 4) & timer(base + 8, 0) & timer(base + 8, 4) & sessionDefn &
      session(base, base + 10)
    let (a, ws) = activities(body)
    check ws.kinds.count(wkOutsideTimerSegment) == 2
    for c in a[0].coords:
      check a[0].stretches.countIt(c.t >= it.startT and c.t <= it.endT) == 1

  test "each session has the segments of its own events":
    let body =
      recordDefn & at(base + 1) & at(base + 101) & timerDefn & timer(base, 0) &
      timer(base + 50, 4) & timer(base + 100, 0) & timer(base + 150, 4) & sessionDefn &
      session(base, base + 50) & session(base + 100, base + 150)
    let (a, _) = activities(body)
    check a.len == 2
    check a[0].stretches == @[sp(unixBase, unixBase + 50)]
    check a[1].stretches == @[sp(unixBase + 100, unixBase + 150)]

suite "extract: cleaning the positions":
  # about 8 m a second north (800 semicircles), a record every second
  func moving(i: int, offTrack = 0): seq[byte] =
    at(base + i, lat = north45 + i * 800 + offTrack)

  test "a spike is dropped, said once, and the other positions are kept":
    var body = recordDefn
    for i in 0 ..< 20:
      body = body & moving(i, (if i == 10: 30000 else: 0))
    body = body & sessionDefn & session(base, base + 19)
    let (a, ws) = activities(body)
    check a[0].coords.len == 19
    check a[0].coords.allIt(it.t != unixBase + 10)
    check ws.kinds.count(wkBadPosition) == 1 and ws.len == 1

  test "a jump that does not return splits the stretch":
    var body = recordDefn
    for i in 0 ..< 40:
      body = body & moving(i, (if i >= 20: 60000 else: 0))
    body = body & sessionDefn & session(base, base + 39)
    let (a, ws) = activities(body)
    check a[0].coords.len == 40
    check a[0].stretches ==
      @[sp(unixBase, unixBase + 19), sp(unixBase + 20, unixBase + 39)]
    check a[0].breaks.mapIt(it.kind) == @[bkError]
    check ws.kinds.count(wkPositionJump) == 1

  test "a clean ride has no cleaning warnings":
    var body = recordDefn
    for i in 0 ..< 20:
      body = body & moving(i)
    let (a, ws) = activities(body & sessionDefn & session(base, base + 19))
    check a[0].coords.len == 20 and ws.len == 0

suite "breaks: real files":
  test "the ride: its 20 timer segments are one stretch, its gaps pauses (auto-pauses the rider did not leave)":
    var ws: seq[Warning]
    let a = readActivities(p, readBytes(ride), ws)
    check a[0].stretches.len == 1
    check a[0].breaks.len > 0 and a[0].breaks.allIt(it.kind == bkPause)
    # the stretch covers the ride from the first start to the last stop: elapsed time, pauses included
    let span = a[0].stretches[0].endT - a[0].stretches[0].startT
    check abs(float(span) - float(a[0].endT - a[0].startT)) <= 20.0
    check ws.kinds.count(wkOutsideTimerSegment) == 0

  test "every coordinate of every importable test file is in exactly one stretch; the breaks are in the riding, in order":
    var files = 0
    for dir in ["sdk", "personal", "other", "python-fitparse"]:
      for path in walkFiles(testSource / dir / "*"):
        if path.splitFile.ext.toLowerAscii != ".fit":
          continue
        var ws: seq[Warning]
        let a =
          try:
            readActivities(p, readBytes(path), ws)
          except NchError:
            continue
        inc files
        for act in a:
          let stretches = act.stretches
          for k, g in stretches:
            check g.startT <= g.endT
            if k > 0:
              check g.startT > stretches[k - 1].endT
          for k, b in act.breaks:
            check act.riding.startT <= b.startT and b.startT < b.endT and
              b.endT <= act.riding.endT
            if k > 0:
              check act.breaks[k - 1].startT <= b.startT
          for c in act.coords:
            if stretches.countIt(c.t >= it.startT and c.t <= it.endT) != 1:
              checkpoint path & ": coordinate at " & $c.t
              fail()
    check files > 30

suite "activities: damaged values are dropped before they reach the arrays":
  test "a position off the Earth is dropped, with a warning":
    let body =
      recordDefn & at(base, lat = 0x50000000) & at(base + 1) & at(base + 2) & sessionDefn &
      session(base, base + 2)
    let (a, ws) = activities(body)
    check a[0].coords.len == 2
    check ws.kinds.count(wkPositionOffEarth) == 1

  test "a record far outside its session (a damaged timestamp) is dropped, with a warning":
    let body =
      recordDefn & at(base) & at(base + 1) & at(base + 3_000_000_000) & sessionDefn &
      session(base, base + 2)
    let (a, ws) = activities(body)
    check a[0].coords.len == 2
    check ws.kinds.count(wkOutsideSession) == 1

  test "a record within an hour of its session is kept":
    let body =
      recordDefn & at(base) & at(base + 1) & at(base + 3_600) & sessionDefn &
      session(base, base + 2)
    let (a, ws) = activities(body)
    check a[0].coords.len == 3
    check ws.kinds.count(wkOutsideSession) == 0

  test "a session lasting more than 30 days refuses the file":
    try:
      discard activities(
        recordDefn & at(base) & sessionDefn & session(base, base + 31 * 86_400)
      )
      check false
    except ImportError as e:
      check e.kind == ifBadTime

suite "fit: a ride's recording":
  test "every sport of the program's has its FIT name in the profile, and each name is one sport's":
    var names: seq[string]
    for name in p.types.must("sport").toName.values:
      names.add name
    for k, n in sportNames:
      checkpoint $k
      check n in names
    for k, n in sportNames:
      for j, m in sportNames:
        check k == j or n != m

  test "a sport the program knows is its word; another is FIT's own; generic or none is not said":
    check sportWord("cycling") == some("cycling")
    check sportWord("running") == some($skRunning)
    check sportWord("open_water") == some("open_water")
    check sportWord("generic").isNone
    check sportWord("").isNone

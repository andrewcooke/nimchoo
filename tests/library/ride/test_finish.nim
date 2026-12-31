import std/[options, sequtils, strutils, unittest]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/ride/[coord, finish, recording, stretch]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/warnings/warnings

suite "activities: the ground covered":
  func dist(pairs: openArray[(int, float)]): seq[Sample] =
    for (t, v) in pairs:
      result.add (t: UnixTime(t), v: v)

  func coordAt(t: int, metres: float): Coord =
    Coord(t: UnixTime(t), lon: -90.0, lat: -45.0 + metres / 111_195.0)

  let one = @[Span(startT: UnixTime(0), endT: UnixTime(100))]
  let one2 = @[Span(startT: UnixTime(0), endT: UnixTime(200))]

  func total(
      d: seq[Sample], coords: seq[Coord], stretches: seq[Span], ws: var seq[Warning]
  ): Option[float] =
    distanceOf(runningDistance(d, coords, stretches, ws))

  test "the running distance: from 0 at the first reading, at each, never falling; a value not a reading left out":
    var ws: seq[Warning]
    check runningDistance(
      dist([(0, 500.0), (10, 600.0), (20, 0.0), (30, 40.0)]), @[], one, ws
    ) == dist([(0, 0.0), (10, 100.0), (20, 100.0), (30, 140.0)])
    check runningDistance(dist([(0, 0.0), (5, NaN), (10, 100.0)]), @[], one, ws) ==
      dist([(0, 0.0), (10, 100.0)])
  test "without the device's, at each position, along the stretches":
    var ws: seq[Warning]
    let r = runningDistance(@[], @[coordAt(0, 0), coordAt(10, 100)], one, ws)
    check r.mapIt(int64(it.t)) == @[0'i64, 10] and r[0].v == 0.0 and
      abs(r[1].v - 100.0) < 1.0
  test "the device's distance, as the sum of its increases: a restart from zero and a fall are no ground":
    var ws: seq[Warning]
    check total(dist([(0, 0.0), (10, 100.0), (20, 250.0)]), @[], one, ws) == some(250.0)
    check total(dist([(0, 500.0), (10, 600.0), (20, 0.0), (30, 40.0)]), @[], one, ws) ==
      some(140.0) # (a crash: the device counts again from zero)
    check total(dist([(0, 0.0), (10, 100.0), (11, 99.0), (20, 150.0)]), @[], one, ws) ==
      some(151.0)
    check total(dist([(0, 7.0)]), @[], one, ws) == some(0.0)
  test "a file without it: the positions, along each stretch and not across a break":
    var ws: seq[Warning]
    let coords =
      @[coordAt(0, 0), coordAt(10, 100), coordAt(50, 5100), coordAt(60, 5200)]
    let whole = total(@[], coords, one, ws).get
    check abs(whole - 5200.0) < 1.0
    let cut = @[
      Span(startT: UnixTime(0), endT: UnixTime(10)),
      Span(startT: UnixTime(50), endT: UnixTime(60)),
    ]
    check abs(total(@[], coords, cut, ws).get - 200.0) < 1.0
      # (the car, between, is no ground)
  test "neither: none":
    var ws: seq[Warning]
    check total(@[], @[], one, ws).isNone
    check ws.len == 0

  test "a jump in the distance that the positions bear out is kept: the ground missed while the GPS was lost":
    var ws: seq[Warning]
    var d = @[(0, 0.0)]
    for t in 1 .. 99:
      d.add (t, 0.0) # (the device's distance stands still while there is no fix)
    d.add (100, 2600.0)
    let coords = @[coordAt(0, 0), coordAt(100, 2500)]
      # (a road a little longer than the straight line)
    check total(dist(d), coords, one, ws) == some(2600.0)
    check ws.len == 0

  test "a jump is spread over the time the distance stood still before it, evenly, from its last increase":
    var ws: seq[Warning]
    var d = @[(0, 0.0), (10, 100.0)]
    for t in 11 .. 109:
      d.add (t, 100.0) # (the fix lost at 10 s: the device repeats its last value)
    d.add (110, 2700.0)
    let coords = @[coordAt(10, 100), coordAt(110, 2600)]
    let r = runningDistance(dist(d), coords, one2, ws)
    check r[^1].v == 2700.0
    check r.filterIt(it.t == UnixTime(60))[0].v == 1400.0 # (half way: 100 + 2600 / 2)
    check r.filterIt(it.t == UnixTime(10))[0].v == 100.0 and
      r.filterIt(it.t == UnixTime(5)).len == 0
  test "not into a break before it, and a jump with no still time before it stays":
    var ws: seq[Warning]
    var d = @[(0, 0.0)]
    for t in 1 .. 99:
      d.add (t, 0.0)
    d.add (100, 2000.0)
    let coords = @[coordAt(0, 0), coordAt(100, 1900)]
    let cut = @[
      Span(startT: UnixTime(0), endT: UnixTime(40)),
      Span(startT: UnixTime(60), endT: UnixTime(200)),
    ]
    let r = runningDistance(dist(d), coords, cut, ws)
    check r.filterIt(it.t == UnixTime(50))[0].v == 0.0 # (in the break)
    check r.filterIt(it.t == UnixTime(80))[0].v == 1000.0 # (half of 60 .. 100)
    let quick = runningDistance(
      dist([(0, 0.0), (1, 10.0), (2, 600.0)]),
      @[coordAt(0, 0), coordAt(2, 600)],
      one,
      ws,
    )
    check quick[1].v == 10.0 and quick[2].v == 600.0
  test "a jump the positions do not bear out is replaced by them, with a warning":
    var ws: seq[Warning]
    var d: seq[(int, float)]
    var coords: seq[Coord]
    for t in 0 .. 100:
      d.add (t, 10.0 * float(t) + (if t >= 50: 290.0 else: 0.0))
        # (a damaged reading at 50 s: 300 m in 1 s, kept after)
      coords.add coordAt(t, 10.0 * float(t))
    check abs(total(dist(d), coords, one, ws).get - 1000.0) < 1.0
    check ws.len == 1 and ws[0].kind == wkDistanceJump
    check "300 m in 1 s" in ws[0].msg

  test "with no position to check it against, a jump is capped at the fastest a ride goes":
    var ws: seq[Warning]
    check total(dist([(0, 0.0), (1, 500.0), (2, 510.0)]), @[], one, ws) == some(40.0)
    check ws.len == 1 and ws[0].kind == wkDistanceJump
    var quiet: seq[Warning]
    check total(dist([(0, 0.0), (10, 290.0)]), @[], one, quiet) == some(290.0)
      # (29 m/s: fast, but a ride can)
    check quiet.len == 0

func ev(t: int64, running: bool): TimerEvent =
  TimerEvent(t: UnixTime(t), running: running)
func seg(a, b: int64): TimerSegment =
  TimerSegment(startT: UnixTime(a), endT: UnixTime(b))
func seg(a, b: UnixTime): TimerSegment =
  TimerSegment(startT: a, endT: b)
func spans(gs: seq[TimerSegment]): seq[TimerSegment] =
  ## Only the times (the triggers a file's events give are not the point of most tests).
  gs.mapIt(seg(it.startT, it.endT))

suite "segments: from timer events":
  const (s0, s1) = (UnixTime(100), UnixTime(200)) # the session

  test "no timer events: the whole session":
    check timerSegmentsOf(s0, s1, @[]) == @[seg(100, 200)]

  test "pairs of start and stop":
    check timerSegmentsOf(
      s0, s1, @[ev(100, true), ev(120, false), ev(150, true), ev(200, false)]
    ) == @[seg(100, 120), seg(150, 200)]

  test "a start while running is ignored":
    check timerSegmentsOf(s0, s1, @[ev(100, true), ev(110, true), ev(120, false)]) ==
      @[seg(100, 120)]

  test "a stop while stopped is ignored":
    check timerSegmentsOf(
      s0,
      s1,
      @[ev(100, true), ev(120, false), ev(130, false), ev(150, true), ev(200, false)],
    ) == @[seg(100, 120), seg(150, 200)]

  test "a first event that is a stop: running since the session began":
    check timerSegmentsOf(s0, s1, @[ev(120, false), ev(150, true)]) ==
      @[seg(100, 120), seg(150, 200)]

  test "still running at the end: it stops with the session":
    check timerSegmentsOf(s0, s1, @[ev(100, true), ev(120, false), ev(150, true)]) ==
      @[seg(100, 120), seg(150, 200)]

  test "a stop and a start in the same second are no pause":
    check timerSegmentsOf(
      s0, s1, @[ev(100, true), ev(120, false), ev(120, true), ev(140, false)]
    ) == @[seg(100, 140)]

  test "a pause of one second is a pause":
    check timerSegmentsOf(
      s0, s1, @[ev(100, true), ev(120, false), ev(121, true), ev(140, false)]
    ) == @[seg(100, 120), seg(121, 140)]

  test "events outside the session are clipped":
    check timerSegmentsOf(
      s0, s1, @[ev(50, true), ev(150, false), ev(160, true), ev(300, false)]
    ) == @[seg(100, 150), seg(160, 200)]
    check timerSegmentsOf(s0, s1, @[ev(250, true), ev(260, false)]).len == 0 # after it

func ev(t: int64, running: bool, trigger: Trigger): TimerEvent =
  TimerEvent(t: UnixTime(t), running: running, trigger: trigger)

suite "segments: who started and stopped the timer":
  const (s0, s1) = (UnixTime(100), UnixTime(200))

  test "each segment says who started and stopped it":
    let segs = timerSegmentsOf(
      s0,
      s1,
      @[
        ev(100, true, trManual),
        ev(120, false, trAuto),
        ev(150, true, trOther),
        ev(180, false, trManual),
      ],
    )
    check segs.mapIt((it.startedBy, it.endedBy)) ==
      @[(trManual, trAuto), (trOther, trManual)]

  test "the trigger of the event that counts is the one kept":
    # the second start is ignored (already running), the second stop too
    let segs = timerSegmentsOf(
      s0,
      s1,
      @[
        ev(100, true, trAuto),
        ev(110, true, trManual),
        ev(120, false, trManual),
        ev(125, false, trAuto),
      ],
    )
    check segs.mapIt((it.startedBy, it.endedBy)) == @[(trAuto, trManual)]

func auto(a, b: int64): TimerSegment =
  TimerSegment(
    startT: UnixTime(a), endT: UnixTime(b), startedBy: trAuto, endedBy: trAuto
  )

const metre = 107 ## semicircles in a metre of latitude (2^31 / 180 degrees / 111 km)

func coord(t: int64, metres: float): Coord =
  ## A position `metres` north of 45 degrees south.
  Coord(t: UnixTime(t), lon: -90.0, lat: -45.0 + metres / 111_195.0)

func sp(a, b: int64): Span =
  Span(startT: UnixTime(a), endT: UnixTime(b))
func sp(a, b: UnixTime): Span =
  Span(startT: a, endT: b)

const whole = Span(startT: UnixTime(0), endT: UnixTime(100))
  ## the session, where it matters

func kinds(r: tuple[riding: Span, breaks: seq[Break]]): seq[BreakKind] =
  r.breaks.mapIt(it.kind)

func times(r: tuple[riding: Span, breaks: seq[Break]]): seq[(int64, int64)] =
  r.breaks.mapIt((int64(it.startT), int64(it.endT)))

suite "breaks: what each gap of the timer was":
  test "an auto-pause where the rider stayed is a pause, a chain of them too: one stretch":
    let segs = @[auto(0, 10), auto(40, 50), auto(90, 100)]
    let coords = @[
      coord(0, 0),
      coord(10, 10),
      coord(40, 12),
      coord(50, 20),
      coord(90, 21),
      coord(100, 30),
    ]
    let r = breaksOf(segs, coords, @[], @[], whole)
    check r.riding == sp(0, 100)
    check r.kinds == @[bkPause, bkPause] and
      r.times == @[(10'i64, 40'i64), (50'i64, 90'i64)]
    check stretchesOf(r.riding, r.breaks) == @[sp(0, 100)]

  test "a gap that moved is carried, and the ones either side are judged on their own":
    let segs = @[auto(0, 10), auto(40, 50), auto(90, 100)]
    let coords = @[
      coord(0, 0),
      coord(10, 10),
      coord(40, 12),
      coord(50, 20),
      coord(90, 5000),
      coord(100, 5010),
    ]
    let r = breaksOf(segs, coords, @[], @[], whole)
    check r.kinds == @[bkPause, bkCarried]
    check stretchesOf(r.riding, r.breaks) == @[sp(0, 50), sp(90, 100)]

  test "a manual stop is manual however close":
    var segs = @[auto(0, 10), auto(40, 50)]
    segs[0].endedBy = trManual
    let coords = @[coord(0, 0), coord(10, 0), coord(40, 0), coord(50, 0)]
    check breaksOf(segs, coords, @[], @[], whole).kinds == @[bkManual]

  test "a blink (on at riding speed, for moments) is no break":
    let segs = @[auto(0, 10), auto(20, 30)]
    let coords = @[coord(0, 0), coord(10, 0), coord(20, 100), coord(30, 110)] # 10 m/s
    check breaksOf(segs, coords, @[], @[], whole).breaks.len == 0

  test "bits at either end in which nothing was ridden are dropped: no break, no stretch":
    let segs = @[auto(0, 5), auto(10, 12), auto(40, 50), auto(60, 70)]
    let r = breaksOf(segs, @[coord(40, 0), coord(50, 0)], @[], @[], whole)
    check r.riding == sp(40, 50) and r.breaks.len == 0

  test "a bit at either end with no position is riding if the distance increases in it":
    func at(t: int64, v: float): Sample =
      (t: UnixTime(t), v: v)
    let segs = @[auto(0, 5), auto(10, 20), auto(40, 50), auto(60, 70), auto(80, 85)]
    let coords = @[coord(40, 0), coord(50, 0)]
    let still = @[at(0, 0), at(5, 0), at(10, 0), at(20, 0), at(60, 0), at(70, 0)]
    check breaksOf(segs, coords, still, @[], whole).riding == sp(40, 50)
    let ridden = @[
      at(0, 0),
      at(5, 0),
      at(10, 0),
      at(20, 80),
      at(40, 80),
      at(50, 160),
      at(60, 160),
      at(70, 240),
      at(80, 240),
      at(85, 240),
    ]
    let r = breaksOf(segs, coords, ridden, @[], whole)
    check r.riding == sp(10, 70)
    # (there is no position on one side of each gap, to say how far the rider went)
    check r.kinds == @[bkPause, bkPause]
    # ground that is no reading is no riding; nor is ground added while the timer was stopped
    let damaged = @[at(10, 0), at(20, NaN), at(40, 500), at(50, 560)]
    check breaksOf(segs, coords, damaged, @[], whole).riding == sp(40, 50)

  test "with no positions at all nothing is dropped: an auto-stop is a pause, a stop by hand manual":
    var segs = @[auto(0, 10), auto(40, 50)]
    let r = breaksOf(segs, @[], @[], @[], whole)
    check r.riding == sp(0, 50) and r.kinds == @[bkPause]
    segs[0].endedBy = trManual
    check breaksOf(segs, @[], @[], @[], whole).kinds == @[bkManual]

  test "a segment without positions inside the ride is looked through":
    # a short segment with no fix: the positions either side are what show where the rider was
    let segs = @[auto(0, 10), auto(20, 30), auto(40, 50)]
    let coords = @[coord(0, 0), coord(10, 1), coord(40, 2), coord(50, 3)]
    let r = breaksOf(segs, coords, @[], @[], whole)
    check r.kinds == @[bkPause, bkPause]
    check stretchesOf(r.riding, r.breaks) == @[sp(0, 50)]

  test "a jump that did not return is an error, cutting the stretch it falls inside":
    let segs = @[auto(10, 50)]
    let coords = @[coord(10, 0), coord(50, 0)]
    let r = breaksOf(segs, coords, @[], @[UnixTime(30)], whole)
    check r.kinds == @[bkError] and r.times == @[(29'i64, 30'i64)]
    check stretchesOf(r.riding, r.breaks) == @[sp(10, 29), sp(30, 50)]
    check breaksOf(segs, coords, @[], @[UnixTime(10)], whole).breaks.len == 0
      # (the first second is no cut)
    let two = breaksOf(segs, coords, @[], @[UnixTime(20), UnixTime(40)], whole)
    check stretchesOf(two.riding, two.breaks) == @[sp(10, 19), sp(20, 39), sp(40, 50)]

  test "a jump where a stretch already starts is no error":
    var segs = @[auto(0, 10), auto(40, 50)]
    segs[0].endedBy = trManual
    let coords = @[coord(0, 0), coord(10, 0), coord(40, 0), coord(50, 0)]
    check breaksOf(segs, coords, @[], @[UnixTime(40)], whole).kinds == @[bkManual]

  test "no segment at all: the session is the riding":
    check breaksOf(@[], @[], @[], @[], whole) == (whole, newSeq[Break]())

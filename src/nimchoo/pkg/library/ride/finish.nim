## Making the activities of a recording (`recording.nim`), by the same rules for every format: what was a reader's job
## and is not a format's.
##
## Rules:
## * a recording with no session has no activity, and is refused; a session lasting more than `maxSessionS` refuses it
##   (its times are damaged), an activity's times are damaged no further;
## * a record goes to the last session starting at or before it (records before the first session go to the first), and
##   is dropped, with a warning, if it is more than `sessionSlackS` outside that session's time (a damaged timestamp:
##   real rides have none outside);
## * a position off the Earth is dropped with a warning;
## * records are put in time order, records in the same second keep the last;
## * the positions are cleaned (`clean.nim`);
## * the distance is made one running count from the start (`runningDistance`), stored as the activity's `distance` in
##   place of the device's, so that its last value (the activity's distance) and every reader of it agree;
## * the stretches during which the timer ran (between a timer start and the next stop; the reader gives a stop by the
##   device, as when it is switched off, as a stop: a crash logs no stop of its own) are the activity's timer segments;
##   the riding is from the first to the last (without those at the ends in which nothing was ridden), and what lies
##   between two is a break of a kind (stretch.nim: manual, carried, pause) or none (a blink), with a GPS jump that did
##   not return as a break of its own (error).  Every position lies in the riding.
## * a session is cut at each break longer than `splitS` (the device off for a day and more): each part is an activity
##   (`parts`), with the session's number and its own.

import std/[algorithm, math, options, sequtils, strformat]
import ../../../core/errors
import ../geo/geo
import ../profiling/profiling
import ../readings/readings
import ../time/time
import ../ui/units
import ../warnings/warnings
import ./[activity, clean, coord, recording, stretch]

{.push raises: [].}

const
  maxSessionS = 30 * 86_400
    ## a session lasting longer has damaged times (the longest of the author's 1,113 lasts 13.5 days)
  sessionSlackS = 3_600
    ## how far outside its session's time a record may be and still belong to it

type TimerSegment* = object
  ## A stretch during which the timer ran (a closed interval); what lies between two of them is a break of some kind,
  ## or none (`breaksOf`).
  startT*, endT*: UnixTime
  startedBy*, endedBy*: Trigger
    ## who started and stopped the timer that began and ended it.  A session's
    ## own start and end are no timer events and have the default; the gaps
    ## between segments are what these are looked at for.

func holds(s: ActivityData, t: UnixTime): bool =
  ## Whether a record at `t` belongs to the session (allowing `sessionSlackS` either side).
  int64(t) >= int64(s.startT) - sessionSlackS and
    int64(t) <= int64(s.endT) + sessionSlackS

func merged(segs: seq[TimerSegment]): seq[TimerSegment] =
  ## Segments in time order; those that touch or overlap become one.
  for g in segs:
    if result.len > 0 and g.startT <= result[^1].endT:
      if g.endT > result[^1].endT:
        result[^1].endT = g.endT
        result[^1].endedBy = g.endedBy
    else:
      result.add g

func timerSegmentsOf*(
    startT, endT: UnixTime, events: seq[TimerEvent]
): seq[TimerSegment] =
  ## The segments of a session lasting from `startT` to `endT`, given its timer
  ## events in time order.  A start while running and a stop while stopped
  ## change nothing; a first event that is a stop means the timer was running
  ## from the start of the session; a timer still running at the end stops
  ## there; no events at all is one segment.
  var running = events.len == 0 or not events[0].running
  var since = startT
  var sinceBy: Trigger
  var found: seq[TimerSegment]
  for e in events:
    if e.running and not running:
      running = true
      since = e.t
      sinceBy = e.trigger
    elif not e.running and running:
      running = false
      found.add TimerSegment(
        startT: since, endT: e.t, startedBy: sinceBy, endedBy: e.trigger
      )
  if running:
    found.add TimerSegment(startT: since, endT: endT, startedBy: sinceBy)
  for g in found.mitems:
    g.startT = max(g.startT, startT)
    g.endT = min(g.endT, endT)
  merged(found.filterIt(it.endT >= it.startT))

proc cover(segs: var seq[TimerSegment], coords: seq[Coord], ws: var seq[Warning]) =
  ## Make every coordinate (in time order) lie in a segment: one outside all of
  ## them extends the nearest, with a warning.
  if segs.len == 0:
    return
  var j = 0
  for c in coords:
    while j < segs.high and c.t > segs[j].endT:
      inc j
    if c.t >= segs[j].startT and c.t <= segs[j].endT:
      continue
    # c is before segs[j] (in a gap or before the first) or after the last
    let toPrevious =
      if j > 0:
        c.t - segs[j - 1].endT
      else:
        high(int64)
    let toThis =
      if c.t < segs[j].startT:
        segs[j].startT - c.t
      else:
        c.t - segs[j].endT
    if j > 0 and toPrevious <= toThis:
      segs[j - 1].endT = c.t
    elif c.t < segs[j].startT:
      segs[j].startT = c.t
    else:
      segs[j].endT = c.t
    ws.add wkOutsideTimerSegment,
      0,
      fmt"a coordinate at {c.t} is outside the timer segments; the nearest segment is extended"
  segs = merged(segs)

func believable(distance: seq[Sample]): seq[Sample] =
  ## The device's distance without the values that are not readings (`validValues`).
  distance.filterIt(
    it.v.classify notin {fcNan, fcInf, fcNegInf} and it.v in validValues[rdDistance]
  )

func isEmpty(g: TimerSegment, coords: seq[Coord], distance: seq[Sample]): bool =
  ## Whether nothing was ridden in the segment, as far as the file says: it holds no position, and the device's distance
  ## (`believable`) does not increase in it.
  func inside(t: UnixTime): bool =
    g.startT <= t and t <= g.endT
  if coords.anyIt(inside(it.t)):
    return false
  let during = distance.filterIt(inside(it.t))
  for i in 1 .. during.high:
    if during[i].v > during[i - 1].v:
      return false
  true

func breaksOf*(
    segs: seq[TimerSegment],
    coords: seq[Coord],
    distance: seq[Sample],
    splits: seq[UnixTime],
    session: Span,
): tuple[riding: Span, breaks: seq[Break]] =
  ## The riding and its breaks, from the timer's segments (in time order and disjoint, each coordinate in one, as
  ## `cover` leaves them), the coordinates (in time order) and the times where a GPS jump that did not return split the
  ## line (clean.nim: a coordinate at `t` is the first after it).  The segments at either end in which nothing was
  ## ridden (`isEmpty`: the device started the timer before it had a fix, or stopped it after) are dropped, when the
  ## activity has positions; one with no position in which the device's distance increases is riding, as its ground is
  ## in the activity's distance.  A gap is measured from the last position before it to the first after it; without one
  ## on each side, it cannot be (`unmeasuredKind`).  No segment at all: the session is the riding.
  var segs = segs
  if coords.len > 0:
    let ground = believable(distance)
    while segs.len > 1 and segs[0].isEmpty(coords, ground):
      segs.delete(0)
    while segs.len > 1 and segs[^1].isEmpty(coords, ground):
      segs.setLen(segs.len - 1)
  if segs.len == 0:
    return (session, @[])
  result.riding = Span(startT: segs[0].startT, endT: segs[^1].endT)
  var p = 0 # the first coordinate after the end of the segment before the gap
  for i in 1 .. segs.high:
    let before = segs[i - 1]
    let g = segs[i]
    while p < coords.len and coords[p].t <= before.endT:
      inc p
    let kind =
      if p == 0 or p == coords.len:
        some(unmeasuredKind(before.endedBy, g.startedBy))
      else:
        kindOf(
          Gap(
            seconds: g.startT - before.endT,
            metres: haversine(
              coords[p - 1].lon, coords[p - 1].lat, coords[p].lon, coords[p].lat
            ),
            stoppedBy: before.endedBy,
            restartedBy: g.startedBy,
          )
        )
    if kind.isSome:
      result.breaks.add Break(startT: before.endT, endT: g.startT, kind: kind.get)
  # a jump splits the stretch it falls inside (not one that already starts there)
  let stretches = stretchesOf(result.riding, result.breaks)
  for t in splits:
    for s in stretches:
      if s.startT < t and t <= s.endT:
        result.breaks.add Break(startT: UnixTime(int64(t) - 1), endT: t, kind: bkError)
        break
  result.breaks.sort do(a, b: Break) -> int:
    cmp(int64(a.startT), int64(b.startT))

const splitS* = 12 * 3600
  ## a break longer than this ends an activity, and the next part of the session is another (the
  ## file of the rides of 8 and 10 January 2026, the device switched off for 45 h between them; no
  ## other break of 1,117 activities is over 12 h, and the power events are no rule, as crashes and visits to the doctor
  ## have them too)

func splitAt(a: ActivityData, b: Break): (ActivityData, ActivityData) =
  ## The activity before the break `b` (one of its breaks) and after it: a position or a sample goes to the side of the
  ## break's middle that it is on.
  let mid = UnixTime((int64(b.startT) + int64(b.endT)) div 2)
  var (first, second) = (a, a)
  first.endT = b.startT
  first.riding.endT = b.startT
  second.startT = b.endT
  second.riding.startT = b.endT
  second.part = a.part + 1
  first.coords = a.coords.filterIt(it.t < mid)
  second.coords = a.coords.filterIt(it.t >= mid)
  for rd, list in a.samples:
    first.samples[rd] = list.filterIt(it.t < mid)
    second.samples[rd] = list.filterIt(it.t >= mid)
  first.breaks = a.breaks.filterIt(it.endT <= b.startT)
  second.breaks = a.breaks.filterIt(it.startT >= b.endT)
  (first, second)

func parts*(a: ActivityData): seq[ActivityData] =
  ## The activity cut at each of its breaks longer than `splitS` (of any kind), each part numbered; itself if it has
  ## none.
  var rest = a
  for b in a.breaks:
    if int64(b.endT) - int64(b.startT) > splitS:
      let (before, after) = splitAt(rest, b)
      result.add before
      rest = after
  result.add rest

const windingFactor = 1.5
  ## how much longer than the straight line between two positions the road between them may be

func straightAcross(coords: seq[Coord], k: var int, a, b: UnixTime): Option[float] =
  ## The straight line from the last position at or before `a` to the first at or after `b`; none if there is not one on
  ## each side.  `k` walks forward with `a` (the calls come in time order).
  while k + 1 < coords.len and coords[k + 1].t <= a:
    inc k
  if coords.len == 0 or coords[k].t > a:
    return none(float)
  var m = k
  while m < coords.high and coords[m].t < b:
    inc m
  if coords[m].t < b:
    return none(float)
  some(haversine(coords[k].lon, coords[k].lat, coords[m].lon, coords[m].lat))

func stretchStart(stretches: seq[Span], t: UnixTime): UnixTime =
  ## The start of the stretch of riding that `t` is in; `t` itself if none is.
  for s in stretches:
    if s.startT <= t and t <= s.endT:
      return s.startT
  t

func spreadBack(running: var seq[Sample], up: float, since, at: UnixTime) =
  ## Spread `up` metres, added at `at`, evenly over the time the running distance stood still before it (back to its
  ## last increase, and not before `since`): those samples rise to it, in proportion to their time.
  var j = running.high
  while j > 0 and running[j - 1].v == running[j].v and running[j - 1].t >= since:
    dec j
  let t0 = float(int64(running[j].t))
  let span = float(int64(at)) - t0
  for m in j + 1 .. running.high:
    running[m].v += up * (float(int64(running[m].t)) - t0) / span

func runningDistance*(
    distance: seq[Sample],
    coords: seq[Coord],
    stretches: seq[Span],
    ws: var seq[Warning],
): seq[Sample] =
  ## The ground an activity covered from its start, in metres, at each second it is known: what is stored as its
  ## `distance`, and its last value the activity's distance (`distanceOf`), so that every reader counts it one way.
  ## From the device's own `distance` (a wheel sensor's, or its smoothed GPS: better than the length of straight lines
  ## between positions), as the sum of its increases: a crash may start it again from zero, and a fall is no ground
  ## covered; a value that is not a reading (`validValues`) is left out.  An increase faster than any ride goes
  ## (`clean.tuning`) is checked against the positions: after the GPS is lost the device adds the ground it missed at
  ## once when the fix comes back, and that is real, so it is kept if the positions either side bear it out (up to
  ## `windingFactor` times the straight line between them, and each position's error); a damaged reading is not, and is
  ## replaced by that straight line; with no position on one side it is capped at the fastest speed.  A warning says how
  ## many.  Either way the ground was covered while the distance stood still before the jump (the device repeats its
  ## last value until the fix comes back: 330 s in a tunnel), so the jump is spread over that time, evenly, from the
  ## last increase to the jump (within the stretch of riding the jump is in: not into a break); a jump with no such time
  ## before it stays.  A file without the device's distance: the length of the positions along each stretch (not across
  ## a break: a car is not riding), at each position.  Neither: none.
  let device = believable(distance)
  if device.len > 0:
    let tune = tuning()
    var total = 0.0
    var k = 0
    var (replaced, first, said) = (0, 0'i64, "")
    result.add Sample(t: device[0].t, v: 0.0)
    for i in 1 .. device.high:
      let (a, b) = (device[i - 1], device[i])
      var up = max(0.0, b.v - a.v)
      let dt = float(int64(b.t) - int64(a.t))
      if up > tune.fastestMps * max(1.0, dt):
        let across = straightAcross(coords, k, a.t, b.t)
        let allowed =
          if across.isSome:
            windingFactor * across.get + 2.0 * tune.leewayM
          else:
            tune.fastestMps * max(1.0, dt)
        if up > allowed:
          let instead = if across.isSome: across.get else: allowed
          if replaced == 0:
            first = int64(a.t)
            let why =
              if across.isSome:
                "the positions either side"
              else:
                "the fastest a ride goes, with no position to say"
            said =
              fmt"{int(round(up))} m in {int64(dt)} s, taken as {int(round(instead))} m ({why})"
          inc replaced
          up = instead
        spreadBack(result, up, stretchStart(stretches, b.t), b.t)
      total += up
      result.add Sample(t: b.t, v: total)
    if replaced > 0:
      ws.add wkDistanceJump,
        0, fmt"{replaced} replaced; the first at second {first}: {said}"
    return
  if coords.len == 0:
    return
  var total = 0.0
  var k = 0
  result.add Sample(t: coords[0].t, v: 0.0)
  for i in 1 .. coords.high:
    while k < stretches.high and coords[i].t > stretches[k].endT:
      inc k
    let s = stretches[k]
    if coords[i - 1].t >= s.startT and coords[i].t <= s.endT:
      total +=
        haversine(coords[i - 1].lon, coords[i - 1].lat, coords[i].lon, coords[i].lat)
    result.add Sample(t: coords[i].t, v: total)

func distanceOf*(running: seq[Sample]): Option[float] =
  ## The activity's distance: the last of its running distance (`runningDistance`); none without one.
  if running.len > 0:
    some(running[^1].v)
  else:
    none(float)

proc sortedUnique(fixes: seq[Fix], ws: var seq[Warning]): seq[Coord] =
  ## Time order; of several in one second the last (by appearance) is kept.
  var raw = fixes
  raw.sort do(a, b: Fix) -> int:
    result = cmp(a.coord.t, b.coord.t)
    if result == 0:
      result = cmp(a.index, b.index)
  for f in raw:
    if result.len > 0 and result[^1].t == f.coord.t:
      ws.add wkDuplicateTime,
        f.offset, fmt"several records at second {f.coord.t}; the last is kept"
      result[^1] = f.coord
    else:
      result.add f.coord

func cleaningWarnings(c: Cleaned, ws: var seq[Warning]) =
  ## One warning of each kind for what the cleaning did to an activity: how many, and the first second.
  var count: array[Fault, int]
  var first: array[Fault, int64]
  for d in c.dropped:
    if count[d.fault] == 0 or int64(d.t) < first[d.fault]:
      first[d.fault] = int64(d.t)
    inc count[d.fault]
  for f in Fault:
    if count[f] > 0:
      let kind =
        case f
        of fStale: wkStalePosition
        of fSpike: wkBadPosition
        of fFirstFix: wkPoorFirstFix
      ws.add kind, 0, fmt"{count[f]} dropped ({$f}); the first at second {first[f]}"
  if c.splits.len > 0:
    ws.add wkPositionJump,
      0,
      fmt"{c.splits.len} jumps that did not return: split at second {int64(c.splits[0])} (and later)"

proc uniqueSamples(raw: seq[RawSample]): Samples =
  ## By reading, in time order; of several in one second the last (by appearance) is kept.
  ## (The duplicate seconds are already warned about for the positions.)
  var raw = raw
  raw.sort do(a, b: RawSample) -> int:
    result = cmp(a.sample.t, b.sample.t)
    if result == 0:
      result = cmp(a.index, b.index)
  for x in raw:
    let list = addr result[x.reading]
    if list[].len > 0 and list[][^1].t == x.sample.t:
      list[][^1] = x.sample
    else:
      list[].add x.sample

func activityOf(
    h: SessionHead, index: int, utcOffsetS: Option[int], devices: Devices
): ActivityData {.raises: [ImportError].} =
  ## The activity of a session, before its records are given to it.
  let lasts = int64(h.endT) - int64(h.startT)
  if lasts > maxSessionS:
    raiseImport(
      ifBadTime,
      fmt"session {index} lasts {lasts div 86_400} days: its times are damaged",
    )
  ActivityData(
    session: index,
    startT: h.startT,
    endT: h.endT,
    utcOffsetS: utcOffsetS,
    sport: h.sport,
    subSport: h.subSport,
    devices: devices,
  )

proc onEarth(fixes: seq[Fix], ws: var seq[Warning]): seq[Fix] =
  ## The fixes that are positions on the Earth; the others are dropped with a warning.
  for f in fixes:
    let c = f.coord
    if abs(c.lat) <= 90.0 and abs(c.lon) <= 180.0:
      result.add f
    else:
      ws.add wkPositionOffEarth,
        f.offset,
        fmt"a position at {c.lat:.1f},{c.lon:.1f} is not on the Earth (dropped)"

proc finish*(
    rec: Recording, ws: var seq[Warning]
): seq[ActivityData] {.raises: [ImportError].} =
  ## The activities of a recording, in order of start time.  Warnings are added to `ws`.  Raises ImportError if it holds
  ## no usable activity.
  if rec.sessions.len == 0:
    raiseImport(ifNoActivity, "no activity in this file (it has no session)")
  var sessions: seq[ActivityData]
  for i, h in rec.sessions:
    sessions.add activityOf(h, i, rec.utcOffsetS, rec.devices)
  sessions.sort do(a, b: ActivityData) -> int:
    result = cmp(a.startT, b.startT)
    if result == 0:
      result = cmp(a.session, b.session)
  let coords = sortedUnique(onEarth(rec.fixes, ws), ws)
  var outside = newSeq[int](sessions.len) # records dropped from each session
  var k = 0 # the session the positions are being given to
  for c in coords:
    while k + 1 < sessions.len and sessions[k + 1].startT <= c.t:
      inc k
    if sessions[k].holds(c.t):
      sessions[k].coords.add c
    else:
      inc outside[k]
  # clean the positions of each session (before the stretches are worked out from them)
  var splits = newSeq[seq[UnixTime]](sessions.len)
  for i, s in sessions.mpairs:
    var cleaned: Cleaned
    timed "import: clean positions":
      cleaned = cleanCoords(s.coords)
    s.coords = cleaned.kept
    splits[i] = cleaned.splits
    cleaningWarnings(cleaned, ws)
  # the other readings go to sessions the same way
  for rd, list in uniqueSamples(rec.samples):
    var first = 0 # the samples of a session are those before the next one starts
    for k in 0 ..< sessions.len:
      let limit =
        if k + 1 < sessions.len:
          sessions[k + 1].startT
        else:
          UnixTime(high(int64))
      var after = first
      while after < list.len and list[after].t < limit:
        inc after
      if after > first:
        let kept = list[first ..< after].filterIt(sessions[k].holds(it.t))
        outside[k] += after - first - kept.len
        if kept.len > 0:
          sessions[k].samples[rd] = kept
      first = after
  for k, n in outside:
    if n > 0:
      let records = counted(n, "record", "records")
      ws.add wkOutsideSession,
        0,
        fmt"session {sessions[k].session}: {records} more than an hour outside its time (dropped)"
  # timer events go to sessions the way positions do; then the segments
  var timer = rec.timer
  timer.sort do(a, b: TimerEvent) -> int:
    cmp(a.t, b.t)
  var perSession = newSeq[seq[TimerEvent]](sessions.len)
  k = 0
  for e in timer:
    while k + 1 < sessions.len and sessions[k + 1].startT <= e.t:
      inc k
    perSession[k].add e
  for i, s in sessions.mpairs:
    var segs = timerSegmentsOf(s.startT, s.endT, perSession[i])
    cover(segs, s.coords, ws)
    (s.riding, s.breaks) = breaksOf(
      segs,
      s.coords,
      s.samples[rdDistance],
      splits[i],
      Span(startT: s.startT, endT: s.endT),
    )
  for s in sessions:
    for p in s.parts:
      var p = p
      p.samples[rdDistance] =
        runningDistance(p.samples[rdDistance], p.coords, p.stretches, ws)
      p.distanceM = distanceOf(p.samples[rdDistance])
      result.add p

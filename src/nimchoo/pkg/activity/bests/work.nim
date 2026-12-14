## Working out the best times of the rides, and keeping them (`best`, `bests_done`): each ride not yet looked at, once,
## from the device's distance (`series`) and the height climbed (`altitude.climbing`).  A ride with positions but not
## yet the heights of the ground under them waits (as for the climbs); one without positions has only the distances.

import std/options
import ../../../core/[errors, ids]
import ../../library/readings/readings
import ../../resource/db/[statement, store]
import ../../spine/series/stored
import ../altitude/ascent
import ./[targets, windows]

{.push raises: [].}

type
  Best* = object ## a ride's fastest stretch over a target
    target*: Target
    window*: Window
    startM*: Option[float]
      ## the device's distance from the start of the ride where it began; none for a ride without one

  Done* = object ## what a pass did
    rides*: int ## looked at
    waiting*: int ## left for want of the heights of the ground

func bestsOf*(distance, climbed: Running): seq[Best] =
  ## The fastest stretch over each target that the ride reaches, in the order of the targets.
  for t in Target:
    let r =
      case t.measure
      of msDistance: distance
      of msClimbed: climbed
    if r.t.len > 0:
      let w = fastest(r, t.amountM)
      if w.isSome:
        let startM =
          if distance.t.len > 0:
            some(distance.atTime(w.get.startT))
          else:
            none(float)
        result.add Best(target: t, window: w.get, startM: startM)

proc distanceOf(db: DbConn, id: ActivityId): Running {.raises: [StoreError].} =
  ## The device's distance as the ride's distance is counted (`ride/finish.distanceOf`): its increases added up from 0
  ## (a crash may start it again from zero, and a fall is no ground covered).
  let series = readSeries(db, id, rdDistance)
  var total = 0.0
  for i, (t, d) in series:
    if i > 0:
      total += max(0.0, d - series[i - 1][1])
    result.t.add float(int64(t))
    result.total.add total

proc climbedOf(db: DbConn, id: ActivityId): Running {.raises: [StoreError].} =
  ## The height climbed since the start (none without the heights of the ground: those rides wait).
  for c in climbing(db, id).get(@[]):
    result.t.add c.t
    result.total.add c.climbedM

proc ensureBests*(
    st: Store, progress: proc(done, total: int) {.closure, raises: [].} = nil
): Done {.raises: [StoreError].} =
  ## Work out and keep the best times of every activity not yet looked at that is ready (`waiting`: those that are not),
  ## saying how far it has got after each.  One done meanwhile by another `nch` is left as it is (it is the same).
  let todo = st.db.query(
    tuple[id: ActivityId, ready: bool],
    "select a.id, p.activity_id is null or h.activity_id is not null from activity a " &
      "left join bests_done d on d.activity_id = a.id " &
      "left join series p on p.activity_id = a.id and p.reading = 'position' " &
      "left join terrain h on h.activity_id = a.id " &
      "where d.activity_id is null order by a.id",
  )
  var ready: seq[ActivityId]
  for row in todo:
    if row.ready:
      ready.add row.id
    else:
      inc result.waiting
  for k, id in ready:
    let bests = bestsOf(distanceOf(st.db, id), climbedOf(st.db, id))
    st.writing:
      let done = st.db.scalar(
        int, "select count(*) from bests_done where activity_id = :id", id = id
      )
      if done == 0:
        for b in bests:
          st.db.execute(
            """insert into best(activity_id, target, start_epoch, elapsed_s, start_m)
               values (:id, :target, :start, :elapsed, :startM)""",
            id = id,
            target = int64(ord(b.target)),
            start = b.window.startT,
            elapsed = b.window.elapsedS,
            startM = b.startM,
          )
        st.db.execute("insert into bests_done(activity_id) values (:id)", id = id)
    inc result.rides
    if progress != nil:
      progress(k + 1, ready.len)

## Working out the best times of the rides, and keeping them (`best`, `bests_done`): each ride not yet looked at, once,
## from the ride's running distance (`series`) and its altitude (`altitude`, as the climbs are).  A ride with positions
## but not yet the heights of the ground under them waits (as for the climbs); one without positions has only the
## distances.

import std/options
import ../../../core/[errors, ids]
import ../../library/readings/readings
import ../../resource/db/[statement, store]
import ../../spine/series/stored
import ../altitude/[blend, profile]
import ./[gains, targets, windows]

{.push raises: [].}

type
  Best* = object ## a ride's fastest stretch over a target
    target*: Target
    window*: Window
    startM*: Option[float]
      ## the ride's distance from its start where it began; none for a ride without one

  Done* = object ## what a pass did
    rides*: int ## looked at
    waiting*: int ## left for want of the heights of the ground

func bestsOf*(distance: Running, profiles: openArray[Profile]): seq[Best] =
  ## The fastest stretch over each target that the ride reaches, in the order of the targets.
  for t in Target:
    let w =
      case t.measure
      of msDistance:
        fastest(distance, t.amountM)
      of msGain:
        fastestGain(profiles, t.amountM)
    if w.isSome:
      let startM =
        if distance.t.len > 0:
          some(distance.atTime(w.get.startT))
        else:
          none(float)
      result.add Best(target: t, window: w.get, startM: startM)

proc distanceOf(db: DbConn, id: ActivityId): Running {.raises: [StoreError].} =
  ## The ride's running distance, as the import stored it (`ride/finish.runningDistance`): its last value is the ride's
  ## distance.
  for (t, d) in readSeries(db, id, rdDistance):
    result.t.add float(int64(t))
    result.total.add d

proc profilesOf(db: DbConn, id: ActivityId): seq[Profile] {.raises: [StoreError].} =
  ## The ride's altitude, as the climbs are found in it (none without the heights of the ground: those rides wait).
  rideProfiles(db, id, readTrack(db, id)).get(@[])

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
    let bests = bestsOf(distanceOf(st.db, id), profilesOf(st.db, id))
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

## Bringing the climbs up to date: for every activity not yet looked at, in the order of their start times (all users
## together, so that the catalogue does not depend on whose rides came first), find the climbs in it, and make each that
## is not a stored segment again a segment.  Done when a command wants the climbs (as `ff` does for impulses), and kept.
##
## The rides are matched to the segments first (`segments`, the task `efforts`), so a ride's efforts say which stored
## segments it went over: a climb found on one of them is that segment again.  A new segment is matched, as it is made,
## against every ride already matched (`addMatched`: the ride it came from too, so that a later lap over the same climb
## is that segment again).
##
## A ride's altitude is `altitude`'s (the device's and the terrain's blended): a ride whose heights of the ground are not
## stored yet waits, and so do the rides after it (see `ensureClimbs`).  The climbs are found in each stretch of riding
## (importer/riding.nim), never across a break, so a climb cannot include road the rider did not ride.
##
## Each activity is one transaction, and is then recorded in `climbs_done` (also when nothing was found), so that it is
## not looked at again; the transaction first looks there, as another `nch` may have done the activity since the list of
## those to do was read.  When the method changes, the database is rebuilt (or `clearClimbs`, `nch climbs --all
## --delete`, starts the climbs again).

import std/options
import ../../../core/[errors, ids]
import ../../library/profiling/profiling
import ../../library/ui/units
import ../../resource/db/[statement, store]
import ../../spine/series/stored as series
import ../altitude/[blend, profile]
import ../segments/[efforts, make, match, overlap]
import ./detect

{.push raises: [].}

type Worked* = object
  activities*, segments*, efforts*: int ## the efforts on the new segments
  waiting*: int
    ## activities not looked at because one (the first of them) has positions but no heights of the ground yet
  unmatched*: int
    ## activities not looked at because one (the first of them) is not matched to the segments yet (the task `efforts`
    ## failed, or the activity came after it)

func climbPath(p: Profile, c: Climb): Path =
  ## The route of a climb: the samples of the profile from its start to its end.
  for i in c.first .. c.last:
    result.lon.add p.lon[i]
    result.lat.add p.lat[i]
    result.elev.add p.elev[i]

proc workOn(
    st: Store, id: ActivityId, rides: var Rides, result: var Worked
) {.raises: [StoreError].} =
  ## One activity (inside a transaction made by the caller).
  let make = maker(st)
  let insertClimb = prepareStmt(
    st.db,
    "insert into climb(segment_id, gain_m, gradient_pct, category) values (?, ?, ?, ?)",
  )
  var profiles: seq[Profile]
  timed "climbs: read the ride":
    # (the positions, and the ride's altitude on even steps, the device's and the terrain's blended: `ensureClimbs` looks
    # only at a ride that has its heights, or no positions, which is no track)
    let track = readTrack(st.db, id)
    let stepped = rideProfiles(st.db, id, track)
    if stepped.isSome:
      profiles = stepped.get
      rides.remember(id, track)
  if profiles.len == 0:
    return
  # the climbs this ride has an effort on (a climb is the same again only as a climb: a sector on the same road is not it)
  var matched = st.db.query(
    int64,
    "select distinct e.segment_id from effort e join climb c on c.segment_id = e.segment_id where e.activity_id = :id",
    id = id,
  )
  let foundAt =
    st.db.scalar(int64, "select start_epoch from activity where id = :id", id = id)
  for prof in profiles:
    var climbs: seq[Climb]
    timed "climbs: detect":
      climbs = findClimbs(prof)
    for climb in climbs:
      let route = climbPath(prof, climb)
      # the same climb again only if the ride went over that segment: a climb that overlaps a stored one but stops
      # short of its finish (or starts after its start) earned no effort on it, and is a climb of its own
      var repeat = false
      timed "climbs: is it a repeat":
        repeat = st.isRepeat(route, matched)
      if repeat:
        continue
      let made = addMatched(st, make, rides, climb.length, foundAt, route)
      insertClimb.bindInt(1, made.segment)
      insertClimb.bindReal(2, climb.gain)
      insertClimb.bindReal(3, climb.gradient)
      if climb.category.isSome:
        insertClimb.bindText(4, climb.category.get)
      else:
        insertClimb.bindNull(4)
      insertClimb.run()
      inc result.segments
      result.efforts += made.efforts
      let own = st.db.scalar(
        int,
        "select count(*) from effort where segment_id = :segment and activity_id = :id",
        segment = made.segment,
        id = id,
      )
      if own > 0:
        matched.add made.segment

proc ensureClimbs*(
    st: Store,
    progress: proc(done, total: int, soFar: Worked) {.closure, raises: [].} = nil,
): Worked {.raises: [StoreError].} =
  ## Look at the activities that have not been looked at, and bring the climbs up to date.  It stops at the first (in
  ## time) that has positions but not the heights of the ground under them (`altitude`), or is not matched to the
  ## segments yet (`efforts`): it and those after it wait (`waiting`, `unmatched`), so that the catalogue is what it would
  ## have been had every tile been there.
  let todo = st.db.query(
    tuple[id: ActivityId, matched, heights: bool],
    "select a.id, m.activity_id is not null, t.activity_id is null or h.activity_id is not null " &
      "from activity a " & "left join climbs_done d on d.activity_id = a.id " &
      "left join efforts_done m on m.activity_id = a.id " &
      "left join series t on t.activity_id = a.id and t.reading = 'position' " &
      "left join terrain h on h.activity_id = a.id " &
      "where d.activity_id is null order by a.start_epoch, a.id",
  )
  var upTo = todo.len # those before the first that waits
  for k, row in todo:
    if not row.matched:
      result.unmatched = todo.len - k
    elif not row.heights:
      result.waiting = todo.len - k
    else:
      continue
    upTo = k
    break
  var rides: Rides
  for k in 0 ..< upTo:
    let id = todo[k].id
    var worked = false
    st.writing:
      let done = st.db.scalar(
        int, "select count(*) from climbs_done where activity_id = :id", id = id
      )
      if done == 0:
        workOn(st, id, rides, result)
        st.db.execute(
          "insert into climbs_done(activity_id) values (:activityId)", activityId = id
        )
        worked = true
    if worked:
      inc result.activities
    if progress != nil:
      progress(k + 1, upTo, result)

type Counts* = object
  segments*, efforts*: int
  manual*: int ## of the segments, those with a name given by hand

func describe*(c: Counts): string =
  ## "43 climbs and 220 efforts (of every user)", and what would be lost that cannot be made again:
  ## "43 climbs and 220 efforts (of every user); 2 names given by hand are lost".
  result =
    counted(c.segments, "climb", "climbs") & " and " &
    counted(c.efforts, "effort", "efforts") & " (of every user)"
  if c.manual > 0:
    result.add "; " & $c.manual & (
      if c.manual == 1: " name given by hand is lost"
      else: " names given by hand are lost"
    )

proc countClimbs*(st: Store): Counts {.raises: [StoreError].} =
  ## How many climbs there are, and the efforts on them.
  result.segments = st.db.scalar(int, "select count(*) from climb")
  result.efforts = st.db.scalar(
    int,
    "select count(*) from effort where segment_id in (select segment_id from climb)",
  )
  result.manual = st.db.scalar(
    int,
    "select count(*) from segment s join climb c on c.segment_id = s.id where s.manual = 1",
  )

proc clearClimbs*(st: Store) {.raises: [StoreError].} =
  ## Delete every segment, with the efforts on them (of every user), the record of what was
  ## looked at and the numbers given to names: the next `ensureClimbs` starts again, as in a new database.
  st.writing:
    st.db.execute("delete from climbs_done")
    st.deleteSegments(st.db.query(int64, "select segment_id from climb"))

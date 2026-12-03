## Bringing the climbs up to date: for every activity not yet looked at, in the order of their start
## times (all users together, so that the catalogue does not depend on whose rides came first), find
## the climbs in it and match it against the segments, and match any new segment against the earlier
## rides.  Done when a command wants the climbs (as `ff` does for impulses), and kept.
##
## A ride's altitude is `altitude`'s (the device's and the terrain's blended): a ride whose heights of the ground are not
## stored yet waits, and so do the rides after it (see `ensureClimbs`).
##
## For an activity:
##   1. the segments it may have gone over (its visits to the cells round their gates, `route_cell`): its passes over them are efforts (this needs only positions and
##      times, so a ride with no altitude gets efforts on known climbs);
##   2. its climbs (from the altitude): one that is not a stored segment again becomes a segment;
##   3. a new segment is matched against the ride it came from and every earlier ride that may have gone over it.
## A ride is read as its stretches of riding (importer/track.nim) and everything above is done in each
## stretch, never across a break: a pause the device made by itself is inside a stretch, and a stop by
## hand or a jump (a car, a train) is between two, so an effort or a climb cannot include road the rider
## did not ride.
##
## Each activity is one transaction, and is then recorded in `climbs_done` (also when nothing was
## found), so that it is not looked at again.  When the method changes, the database is rebuilt
## (or `clearClimbs`, `nch climbs --all --delete`, starts the climbs again).

import std/[math, options, tables]
import ../db/statement
import ../db/store
import ../../core/errors
import ../../core/ids
import ../importer/coord
import ../importer/track
import ../altitude/[blend, profile]
import ../util/lookup/lookup
import ../util/profiling/profiling
import ../geo/geo
import ./[detect, match, ordinal, overlap, routes]
import ../ui/units

{.push raises: [].}

const ridePointLimit = 3_000_000 ## about 70 MB

type
  Worked* = object
    activities*, segments*, efforts*: int
    waiting*: int
      ## activities not looked at because one (the first of them) has positions but no heights of the ground yet

  Segments = Table[int64, Path] ## the routes of the segments read so far, by id

  Rides = object
    ## The rides read recently (the same rides are wanted again for each new segment near them),
    ## kept while they hold fewer than `ridePointLimit` points in all.
    paths: Table[int64, seq[Path]]
      ## a path for each stretch of the ride that has two positions
    points: int

func ridePaths(track: Track): seq[Path] =
  ## The positions and times of each stretch of a ride as a path (a stretch of fewer than two
  ## positions holds no line, so none is made).
  for coords in track:
    if coords.len < 2:
      continue
    var p: Path
    for c in coords:
      p.lon.add c.lon
      p.lat.add c.lat
      p.t.add float(int64(c.t))
    result.add p

func pointCount(ride: seq[Path]): int =
  for p in ride:
    result += p.len

func lengthOf(p: Path): float =
  ## Metres along the path, over the ground.
  for i in 1 ..< p.lon.len:
    result += haversine(p.lon[i - 1], p.lat[i - 1], p.lon[i], p.lat[i])

func overRide(segment: Path, ride: seq[Path]): seq[Effort] =
  ## The passes of a ride over a segment: those of each stretch (a pass lies within one), with how far along the ride
  ## each starts (the stretches before it, and the way along its own; not the gaps between stretches, which were not
  ## ridden).
  var before = 0.0
  for p in ride:
    for e in overPaths(segment, p):
      var e = e
      e.startDist += before
      result.add e
    before += lengthOf(p)

proc rideOf(
    st: Store, rides: var Rides, id: ActivityId
): seq[Path] {.raises: [StoreError].} =
  ## The stretches of an activity as paths, read once while it is wanted.
  let key = int64(id)
  if key in rides.paths:
    return rides.paths.getOrDefault(key)
  timed "climbs: read an earlier ride":
    result = ridePaths(readTrack(st.db, id))
  if rides.points + result.pointCount > ridePointLimit:
    rides.paths.clear()
    rides.points = 0
  rides.paths[key] = result
  rides.points += result.pointCount

func climbPath(p: Profile, c: Climb): Path =
  ## The route of a climb: the samples of the profile from its start to its end.
  for i in c.first .. c.last:
    result.lon.add p.lon[i]
    result.lat.add p.lat[i]
    result.elev.add p.elev[i]

const
  segmentsThroughSql* = """select st.segment_id from
      (select g.segment_id, min(v.in_epoch) as t from route_cell v
        join segment_gate_cell g on g.cell = v.cell and g.which = 0
        where v.activity_id = :ride group by g.segment_id) st
      join
      (select g.segment_id, max(v.out_epoch) as t from route_cell v
        join segment_gate_cell g on g.cell = v.cell and g.which = 1
        where v.activity_id = :ride group by g.segment_id) fi
      on fi.segment_id = st.segment_id where st.t < fi.t order by st.segment_id"""
    ## The segments a ride may have gone over: it has a visit to the cells round the segment's first point and, after it (the
    ## first visit to the start block begins before the last visit to the finish block ends), one to the cells round its
    ## last.  The gates are across the route at those two points, so a ride that crosses both has been through the cells round
    ## them (`segment_gate_cell`, made by a trigger when a segment is); the exact test (`overPaths`) says whether it really did.
  ridesThroughSql* = """select st.activity_id from
      (select v.activity_id, min(v.in_epoch) as t from segment_gate_cell g
        join route_cell v on v.cell = g.cell
        where g.segment_id = :segment and g.which = 0 and v.activity_id in (select activity_id from climbs_done)
        group by v.activity_id) st
      join
      (select v.activity_id, max(v.out_epoch) as t from segment_gate_cell g
        join route_cell v on v.cell = g.cell
        where g.segment_id = :segment and g.which = 1 and v.activity_id in (select activity_id from climbs_done)
        group by v.activity_id) fi
      on fi.activity_id = st.activity_id where st.t < fi.t order by st.activity_id"""
    ## the rides already looked at that may have gone over a segment (the same, the other way round)

proc segmentsThrough(
    st: Store, cache: var Segments, ride: ActivityId
): seq[int64] {.raises: [StoreError].} =
  ## The ids of the segments the ride may have gone over; their routes are read into the cache.
  var ids: seq[int64]
  timed "climbs: segments through (query)":
    ids = st.db.query(int64, segmentsThroughSql, ride = ride)
  for id in ids:
    if id notin cache:
      # (not an empty route when it cannot be read: the rides would then be stored as having no efforts on it)
      cache[id] = readRoute(st, id)
    result.add id

proc ridesThrough(st: Store, segment: int64): seq[ActivityId] {.raises: [StoreError].} =
  ## The activities already looked at that may have gone over the segment.
  timed "climbs: rides through (query)":
    result = st.db.query(ActivityId, ridesThroughSql, segment = segment)

proc addEfforts(
    insert: Stmt, segment: int64, activity: ActivityId, efforts: seq[Effort]
): int {.raises: [StoreError].} =
  for e in efforts:
    insert.bindInt(1, segment)
    insert.bindInt(2, activity)
    insert.bindReal(3, e.startT)
    insert.bindReal(4, e.finishT)
    insert.bindReal(5, e.elapsed)
    insert.bindReal(6, e.startDist)
    insert.run()
    inc result

proc workOn(
    st: Store, id: ActivityId, cache: var Segments, rides: var Rides, result: var Worked
) {.raises: [StoreError].} =
  ## One activity (inside a transaction made by the caller).
  let insertEffort = prepareStmt(
    st.db,
    "insert or ignore into effort(segment_id, activity_id, start_epoch, " &
      "finish_epoch, elapsed_s, start_m) values (?, ?, ?, ?, ?, ?)",
  )
  let insertSegment = prepareStmt(
    st.db,
    "insert into segment(length_m, found_epoch, route) values (?, ?, GeomFromText(?, 4326))",
  )
  let insertClimb = prepareStmt(
    st.db,
    "insert into climb(segment_id, gain_m, gradient_pct, category) values (?, ?, ?, ?)",
  )
  var track: Track
  var profiles: seq[Profile]
  timed "climbs: read the ride":
    # (the positions, and the ride's altitude on even steps, the device's and the terrain's blended: `ensureClimbs` looks
    # only at a ride that has its heights, or no positions, which is no track)
    track = readTrack(st.db, id)
    let stepped = rideProfiles(st.db, id, track)
    if stepped.isSome:
      profiles = stepped.get
    else:
      track = @[]
  var ride: seq[Path]
  timed "climbs: ride as paths":
    ride = ridePaths(track)
  if ride.len > 0:
    if rides.points + ride.pointCount > ridePointLimit:
      rides.paths.clear()
      rides.points = 0
    rides.paths[int64(id)] = ride
    rides.points += ride.pointCount
    # 1. the segments that exist
    var matched: seq[int64] # the segments this ride earned an effort on
    for segment in st.segmentsThrough(cache, id):
      timed "climbs: match a ride to a segment":
        let n =
          insertEffort.addEfforts(segment, id, overRide(cache.must(segment), ride))
        result.efforts += n
        if n > 0:
          matched.add segment
    # 2. its climbs, in each stretch of riding (a climb does not cross a break)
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
        insertSegment.bindReal(1, climb.length)
        insertSegment.bindInt(2, foundAt)
        insertSegment.bindText(3, lineStringText(route))
        insertSegment.run()
        let segment = lastInsertId(st.db)
        insertClimb.bindInt(1, segment)
        insertClimb.bindReal(2, climb.gain)
        insertClimb.bindReal(3, climb.gradient)
        if climb.category.isSome:
          insertClimb.bindText(4, climb.category.get)
        else:
          insertClimb.bindNull(4)
        insertClimb.run()
        assignNumber(st, segment)
        cache[segment] = route
        inc result.segments
        # 3. the new segment against the ride it came from, and the earlier rides near it
        let own = insertEffort.addEfforts(segment, id, overRide(route, ride))
        result.efforts += own
        if own > 0:
          matched.add segment
          # (so that a later lap over the same climb is this segment again)
        for other in st.ridesThrough(segment):
          if other != id:
            let otherRide = st.rideOf(rides, other)
            timed "climbs: match a new segment to an earlier ride":
              result.efforts +=
                insertEffort.addEfforts(segment, other, overRide(route, otherRide))
  st.db.execute(
    "insert into climbs_done(activity_id) values (:activityId)", activityId = id
  )

proc ensureClimbs*(
    st: Store,
    progress: proc(done, total: int, soFar: Worked) {.closure, raises: [].} = nil,
): Worked {.raises: [StoreError].} =
  ## Look at the activities that have not been looked at, and bring the segments and efforts up to date.  It stops at
  ## the first (in time) that has positions but not the heights of the ground under them (`altitude`): it and those after
  ## it wait (`waiting`), so that the catalogue is what it would have been had every tile been there.
  let todo = st.db.query(
    tuple[id: ActivityId, ready: bool],
    "select a.id, t.activity_id is null or h.activity_id is not null from activity a " &
      "left join climbs_done d on d.activity_id = a.id " &
      "left join track t on t.activity_id = a.id left join terrain h on h.activity_id = a.id " &
      "where d.activity_id is null order by a.start_epoch, a.id",
  )
  var upTo = todo.len # those before the first that waits
  for k, row in todo:
    if not row.ready:
      upTo = k
      break
  result.waiting = todo.len - upTo
  var cache: Segments
  var rides: Rides
  for k in 0 ..< upTo:
    let id = todo[k].id
    st.writing:
      workOn(st, id, cache, rides, result)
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
    st.db.execute("delete from segment where id in (select segment_id from climb)")
    st.db.execute("delete from segment_name_number")

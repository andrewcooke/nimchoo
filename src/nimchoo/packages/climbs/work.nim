## Bringing the climbs up to date: for every activity not yet looked at, in the order of their start
## times (all users together, so that the catalogue does not depend on whose rides came first), find
## the climbs in it and match it against the sectors, and match any new sector against the earlier
## rides.  Done when a command wants the climbs (as `ff` does for impulses), and kept.
##
## A ride's altitude is `altitude`'s (the device's and the terrain's blended): a ride whose heights of the ground are not
## stored yet waits, and so do the rides after it (see `ensureClimbs`).
##
## For an activity:
##   1. the sectors it may have gone over (its visits to the cells round their gates, `route_cell`): its passes over them are efforts (this needs only positions and
##      times, so a ride with no altitude gets efforts on known climbs);
##   2. its climbs (from the altitude): one that is not a stored sector again becomes a sector;
##   3. a new sector is matched against the ride it came from and every earlier ride that may have gone over it.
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
import ../altitude/blend
import ../util/lookup/lookup
import ../util/profiling/profiling
import ../geo/geo
import ./[detect, match, ordinal, overlap, profile]
import ../ui/units

{.push raises: [].}

const ridePointLimit = 3_000_000 ## about 70 MB

type
  Worked* = object
    activities*, sectors*, efforts*: int
    waiting*: int
      ## activities not looked at because one (the first of them) has positions but no heights of the ground yet

  Sectors = Table[int64, Path] ## the routes of the sectors read so far, by id

  Rides = object
    ## The rides read recently (the same rides are wanted again for each new sector near them),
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

func overRide(sector: Path, ride: seq[Path]): seq[Effort] =
  ## The passes of a ride over a sector: those of each stretch (a pass lies within one), with how far along the ride
  ## each starts (the stretches before it, and the way along its own; not the gaps between stretches, which were not
  ## ridden).
  var before = 0.0
  for p in ride:
    for e in overPaths(sector, p):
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
  sectorsThroughSql* = """select st.sector_id from
      (select g.sector_id, min(v.in_epoch) as t from route_cell v
        join sector_gate_cell g on g.cell = v.cell and g.which = 0
        where v.activity_id = :ride group by g.sector_id) st
      join
      (select g.sector_id, max(v.out_epoch) as t from route_cell v
        join sector_gate_cell g on g.cell = v.cell and g.which = 1
        where v.activity_id = :ride group by g.sector_id) fi
      on fi.sector_id = st.sector_id where st.t < fi.t order by st.sector_id"""
    ## The sectors a ride may have gone over: it has a visit to the cells round the sector's first point and, after it (the
    ## first visit to the start block begins before the last visit to the finish block ends), one to the cells round its
    ## last.  The gates are across the route at those two points, so a ride that crosses both has been through the cells round
    ## them (`sector_gate_cell`, made by a trigger when a sector is); the exact test (`overPaths`) says whether it really did.
  ridesThroughSql* = """select st.activity_id from
      (select v.activity_id, min(v.in_epoch) as t from sector_gate_cell g
        join route_cell v on v.cell = g.cell
        where g.sector_id = :sector and g.which = 0 and v.activity_id in (select activity_id from climbs_done)
        group by v.activity_id) st
      join
      (select v.activity_id, max(v.out_epoch) as t from sector_gate_cell g
        join route_cell v on v.cell = g.cell
        where g.sector_id = :sector and g.which = 1 and v.activity_id in (select activity_id from climbs_done)
        group by v.activity_id) fi
      on fi.activity_id = st.activity_id where st.t < fi.t order by st.activity_id"""
    ## the rides already looked at that may have gone over a sector (the same, the other way round)

proc sectorsThrough(
    st: Store, cache: var Sectors, ride: ActivityId
): seq[int64] {.raises: [StoreError].} =
  ## The ids of the sectors the ride may have gone over; their routes are read into the cache.
  var ids: seq[int64]
  timed "climbs: sectors through (query)":
    ids = st.db.query(int64, sectorsThroughSql, ride = ride)
  for id in ids:
    if id notin cache:
      let route = parseLineString(
        st.db.scalar(
          Option[string], "select AsText(route) from sector where id = :id", id = id
        )
      )
      if route.isNone:
        # (not an empty route: the rides would then be stored as having no efforts on it)
        raiseStore(
          "climb " & $id & " has a route that cannot be read (damaged data): " &
            "run `nch climbs --all --delete` and ask for the climbs again"
        )
      cache[id] = route.get
    result.add id

proc ridesThrough(st: Store, sector: int64): seq[ActivityId] {.raises: [StoreError].} =
  ## The activities already looked at that may have gone over the sector.
  timed "climbs: rides through (query)":
    result = st.db.query(ActivityId, ridesThroughSql, sector = sector)

proc addEfforts(
    insert: Stmt, sector: int64, activity: ActivityId, efforts: seq[Effort]
): int {.raises: [StoreError].} =
  for e in efforts:
    insert.bindInt(1, sector)
    insert.bindInt(2, activity)
    insert.bindReal(3, e.startT)
    insert.bindReal(4, e.finishT)
    insert.bindReal(5, e.elapsed)
    insert.bindReal(6, e.startDist)
    insert.run()
    inc result

proc workOn(
    st: Store, id: ActivityId, cache: var Sectors, rides: var Rides, result: var Worked
) {.raises: [StoreError].} =
  ## One activity (inside a transaction made by the caller).
  let insertEffort = prepareStmt(
    st.db,
    "insert or ignore into effort(sector_id, activity_id, start_epoch, " &
      "finish_epoch, elapsed_s, start_m) values (?, ?, ?, ?, ?, ?)",
  )
  let insertSector = prepareStmt(
    st.db,
    "insert into sector(length_m, gain_m, gradient, category, " &
      "found_epoch, route) values (?, ?, ?, ?, ?, GeomFromText(?, 4326))",
  )
  var track: Track
  timed "climbs: read the ride":
    # (the ride's altitude, the device's and the terrain's blended: `ensureClimbs` looks only at a ride that has its
    # heights, or no positions, which is no track)
    let blended = rideAltitude(st.db, id)
    track =
      if blended.isSome:
        blended.get
      else:
        @[]
  var ride: seq[Path]
  timed "climbs: ride as paths":
    ride = ridePaths(track)
  if ride.len > 0:
    if rides.points + ride.pointCount > ridePointLimit:
      rides.paths.clear()
      rides.points = 0
    rides.paths[int64(id)] = ride
    rides.points += ride.pointCount
    # 1. the sectors that exist
    var matched: seq[int64] # the sectors this ride earned an effort on
    for sector in st.sectorsThrough(cache, id):
      timed "climbs: match a ride to a sector":
        let n = insertEffort.addEfforts(sector, id, overRide(cache.must(sector), ride))
        result.efforts += n
        if n > 0:
          matched.add sector
    # 2. its climbs, in each stretch of riding (a climb does not cross a break)
    let foundAt =
      st.db.scalar(int64, "select start_epoch from activity where id = :id", id = id)
    for coords in track:
      if coords.len < 2:
        continue
      var prof: Profile
      var climbs: seq[Climb]
      timed "climbs: profile and detect":
        prof = buildProfile(coords)
        climbs = findClimbs(prof)
      for climb in climbs:
        let route = climbPath(prof, climb)
        # the same climb again only if the ride went over that sector: a climb that overlaps a stored one but stops
        # short of its finish (or starts after its start) earned no effort on it, and is a climb of its own
        var repeat = false
        timed "climbs: is it a repeat":
          repeat = st.isRepeat(route, matched)
        if repeat:
          continue
        insertSector.bindReal(1, climb.length)
        insertSector.bindReal(2, climb.gain)
        insertSector.bindReal(3, climb.gradient)
        if climb.category.isSome:
          insertSector.bindText(4, climb.category.get)
        else:
          insertSector.bindNull(4)
        insertSector.bindInt(5, foundAt)
        insertSector.bindText(6, lineStringText(route))
        insertSector.run()
        let sector = lastInsertId(st.db)
        assignNumber(st, sector)
        cache[sector] = route
        inc result.sectors
        # 3. the new sector against the ride it came from, and the earlier rides near it
        let own = insertEffort.addEfforts(sector, id, overRide(route, ride))
        result.efforts += own
        if own > 0:
          matched.add sector
          # (so that a later lap over the same climb is this sector again)
        for other in st.ridesThrough(sector):
          if other != id:
            let otherRide = st.rideOf(rides, other)
            timed "climbs: match a new sector to an earlier ride":
              result.efforts +=
                insertEffort.addEfforts(sector, other, overRide(route, otherRide))
  st.db.execute(
    "insert into climbs_done(activity_id) values (:activityId)", activityId = id
  )

proc ensureClimbs*(
    st: Store,
    progress: proc(done, total: int, soFar: Worked) {.closure, raises: [].} = nil,
): Worked {.raises: [StoreError].} =
  ## Look at the activities that have not been looked at, and bring the sectors and efforts up to date.  It stops at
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
  var cache: Sectors
  var rides: Rides
  for k in 0 ..< upTo:
    let id = todo[k].id
    st.beginWrite()
    var done = false
    try:
      workOn(st, id, cache, rides, result)
      st.commit()
      done = true
    finally:
      if not done:
        st.rollback()
    inc result.activities
    if progress != nil:
      progress(k + 1, upTo, result)

type Counts* = object
  sectors*, efforts*: int
  manual*: int ## of the sectors, those with a name given by hand

func describe*(c: Counts): string =
  ## "43 climbs and 220 efforts (of every user)", and what would be lost that cannot be made again:
  ## "43 climbs and 220 efforts (of every user); 2 names given by hand are lost".
  result =
    counted(c.sectors, "climb", "climbs") & " and " &
    counted(c.efforts, "effort", "efforts") & " (of every user)"
  if c.manual > 0:
    result.add "; " & $c.manual & (
      if c.manual == 1: " name given by hand is lost"
      else: " names given by hand are lost"
    )

proc countClimbs*(st: Store): Counts {.raises: [StoreError].} =
  ## How many sectors and efforts there are.
  result.sectors = st.db.scalar(int, "select count(*) from sector")
  result.efforts = st.db.scalar(int, "select count(*) from effort")
  result.manual = st.db.scalar(int, "select count(*) from sector where manual = 1")

proc clearClimbs*(st: Store) {.raises: [StoreError].} =
  ## Delete every sector, with the efforts on them (of every user), the record of what was
  ## looked at and the numbers given to names: the next `ensureClimbs` starts again, as in a new database.
  st.beginWrite()
  var done = false
  try:
    st.db.execute("delete from climbs_done")
    st.db.execute("delete from sector")
    st.db.execute("delete from sector_name_number")
    st.commit()
    done = true
  finally:
    if not done:
      st.rollback()

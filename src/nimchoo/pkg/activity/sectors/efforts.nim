## Matching the rides to the sectors, whatever their kind: the task `efforts` (`upkeep/tasks`), and a new sector
## matched as it is made.
##
## Each ride is matched against each sector once.  The task matches every activity not yet matched (`efforts_done`)
## against the sectors there are; a sector made later (`addMatched`, by the package that finds sectors of its kind)
## is matched, in the same transaction, against every activity already matched.  So the efforts do not depend on the
## order in which rides and sectors came, and a package that finds sectors in a ride (`climbs`) needs this task done
## first: the ride's efforts then say which stored sectors it went over.
##
## A ride is matched stretch by stretch (`series/stored.readTrack`: a stop by hand or a jump is between two stretches),
## so that an effort never includes road the rider did not ride; where an effort starts is measured along the ride's
## stretches, without the gaps between them.  Matching needs only positions and times, so a ride with no altitude has
## efforts too.  The candidates are found in SQL, by the cells a ride went through (`route_cell`) and the cells round
## a sector's gates (`sector_gate_cell`); `overPaths` says whether the ride really went over.

import std/tables
import ../../../core/[errors, ids, line, markup]
import ../../library/geo/geo
import ../../library/lookup/lookup
import ../../library/profiling/profiling
import ../../library/ride/coord
import ../../library/ui/[units, vocabulary]
import ../../resource/db/[statement, store]
import ../../spine/series/stored as series
import ../../spine/user/session
import ../../registry/upkeep/[step, upkeep]
import ./[make, match, routes]

{.push raises: [].}

const ridePointLimit = 3_000_000 ## about 70 MB

type
  Rides* = object
    ## The rides read recently (the same rides are wanted again for each new sector near them), kept while they hold
    ## fewer than `ridePointLimit` points in all: for the length of one piece of work.
    paths: Table[int64, seq[Path]]
      ## a path for each stretch of the ride that has two positions
    points: int

  Matched* = object ## what the task did
    activities*, efforts*: int
    sectors*: int ## the sectors there were to match against

func ridePaths(track: Track): seq[Path] =
  ## The positions and times of each stretch of a ride as a path (a stretch of fewer than two positions holds no line,
  ## so none is made).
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

proc keep(rides: var Rides, id: ActivityId, ride: seq[Path]) =
  if rides.points + ride.pointCount > ridePointLimit:
    rides.paths.clear()
    rides.points = 0
  rides.paths[int64(id)] = ride
  rides.points += ride.pointCount

proc remember*(rides: var Rides, id: ActivityId, track: Track) =
  ## A ride the caller has read already (`readTrack`), so that it is not read again when a sector is made on it.
  rides.keep(id, ridePaths(track))

proc rideOf(
    st: Store, rides: var Rides, id: ActivityId
): seq[Path] {.raises: [StoreError].} =
  ## The stretches of an activity as paths, read once while it is wanted.
  let key = int64(id)
  if key in rides.paths:
    return rides.paths.getOrDefault(key)
  timed "efforts: read a ride":
    result = ridePaths(readTrack(st.db, id))
  rides.keep(id, result)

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
        where g.sector_id = :sector and g.which = 0 and v.activity_id in (select activity_id from efforts_done)
        group by v.activity_id) st
      join
      (select v.activity_id, max(v.out_epoch) as t from sector_gate_cell g
        join route_cell v on v.cell = g.cell
        where g.sector_id = :sector and g.which = 1 and v.activity_id in (select activity_id from efforts_done)
        group by v.activity_id) fi
      on fi.activity_id = st.activity_id where st.t < fi.t order by st.activity_id"""
    ## the rides already matched that may have gone over a sector (the same, the other way round)

proc matchRide(
    st: Store, make: Maker, id: ActivityId, routes: var Table[int64, Path]
): int {.raises: [StoreError].} =
  ## The efforts of one activity on the stored sectors (inside a transaction made by the caller): how many were given.
  var ids: seq[int64]
  timed "efforts: sectors through (query)":
    ids = st.db.query(int64, sectorsThroughSql, ride = id)
  if ids.len == 0:
    return
  var ride: seq[Path]
  timed "efforts: read the ride":
    ride = ridePaths(readTrack(st.db, id))
  for sector in ids:
    if sector notin routes:
      # (not an empty route when it cannot be read: the ride would then be stored as having no efforts on it)
      routes[sector] = readRoute(st, sector)
    timed "efforts: match a ride to a sector":
      result += make.addEfforts(sector, id, overRide(routes.must(sector), ride))

proc addMatched*(
    st: Store,
    make: Maker,
    rides: var Rides,
    lengthM: float,
    foundAt: int64,
    route: Path,
): tuple[sector: int64, efforts: int] {.raises: [StoreError].} =
  ## A new sector (`make.addSector`), matched against every activity already matched (inside the caller's transaction,
  ## which adds the sector's kind): its id, and how many efforts it was given.
  result.sector = make.addSector(st, lengthM, foundAt, route)
  var ids: seq[ActivityId]
  timed "efforts: rides through (query)":
    ids = st.db.query(ActivityId, ridesThroughSql, sector = result.sector)
  for id in ids:
    let ride = st.rideOf(rides, id)
    timed "efforts: match a new sector to a ride":
      result.efforts += make.addEfforts(result.sector, id, overRide(route, ride))

proc ensureEfforts*(
    st: Store,
    progress: proc(done, total: int, soFar: Matched) {.closure, raises: [].} = nil,
): Matched {.raises: [StoreError].} =
  ## Match every activity not yet matched against the stored sectors, each in a transaction that first looks whether
  ## another `nch` has done it meanwhile.
  let todo = st.db.query(
    ActivityId,
    "select id from activity where id not in (select activity_id from efforts_done) order by start_epoch, id",
  )
  result.sectors = st.db.scalar(int, "select count(*) from sector where retired = 0")
  var routes: Table[int64, Path]
  for k, id in todo:
    var worked = false
    st.writing:
      let done = st.db.scalar(
        int, "select count(*) from efforts_done where activity_id = :id", id = id
      )
      if done == 0:
        result.efforts += matchRide(st, maker(st), id, routes)
        st.db.execute(
          "insert into efforts_done(activity_id) values (:activityId)", activityId = id
        )
        worked = true
    if worked:
      inc result.activities
    if progress != nil:
      progress(k + 1, todo.len, result)

func noSectors(matched: Matched): Line =
  ## Why there were no efforts, when there was nothing to match against (an empty database), in `hide`.
  if matched.sectors == 0:
    ~"<hide  (no climbs or segments)>"
  else:
    @[]

func matchingLines*(done, total: int, matched: Matched): seq[Line] =
  ## The two lines that follow the work (`progressLine`, `tallyLine`).
  ##
  ##     matching 120 / 1,986 activities
  ##     efforts 40
  let e = count(matched.efforts)
  @[
    progressLine("matching", done, total, "activity", "activities"),
    tallyLine(~"<good efforts {e}>" & noSectors(matched)),
  ]

proc workOutEfforts(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Match the activities not yet matched, the two lines of `matchingLines` following it.
  let matched = ensureEfforts(
    st,
    proc(done, total: int, soFar: Matched) {.closure, raises: [].} =
      ctx.show(matchingLines(done, total, soFar), false),
  )
  if matched.activities > 0:
    ctx.show(matchingLines(matched.activities, matched.activities, matched), true)
    let activities = counted(matched.activities, "activity", "activities")
    let efforts = counted(matched.efforts, "effort", "efforts")
    result.add StepReport(
      line:
        ~"matched {activities} to the climbs and segments: <good {efforts}>" &
        noSectors(matched)
    )

const effortsTask* = Upkeep(
  name: "efforts",
  keeps: @["effort", "efforts_done", "sector", "sector_gate_cell"],
    # (it may make the sectors it finds efforts on: `make.maker`)
  run: workOutEfforts,
  failed: "the activities not matched could not be matched to the climbs and segments",
) ## the efforts of the activities not yet matched

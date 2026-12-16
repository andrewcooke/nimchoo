## Bringing the segments up to date: the paths of cells chosen from all the rides (`detect.chosenOf`, the same whatever
## the order of the rides), and the stored segments made to match.  A segment whose path is no longer chosen is deleted
## (with its efforts; a retired one is kept, and its path is not made again); a chosen path with no segment is made one,
## and one that cannot be made is remembered (`segment_unmade`) and tried again only when the number of rides along it
## changes.  A ride added changes the choice only near where it went (and where what it changed was in the way of
## another), so an import changes a few segments, and finding them again from all the rides takes a fraction of a second.
##
## A segment's route is cut from one ride along its path (the pass of median length that has no break there: a ride with
## a detour is not taken), from where it leaves the first cell to where it enters the last, and the segment is matched
## against every ride already matched as it is made (`sectors/efforts.addMatched`).  It is kept only if at least the
## least of the `ladder` of rides have an effort on it (else the ride it was cut from is not like the others, and the
## next pass is tried), if it is `minLengthM` or more once cut, and unless half of it lies along a stored sector that is
## not a segment (`overlap.alongShare`: a climb; the choice has dealt with the other segments).  Each path is one
## transaction.

import std/[options, sequtils, sets, strutils, tables]
import ../../../core/[errors, ids]
import ../../library/geo/[cells, geo]
import ../../library/profiling/profiling
import ../../library/ride/coord
import ../../resource/db/[statement, store]
import ../../spine/series/stored as series
import ../sectors/[efforts, make, match, overlap]
import ./detect

{.push raises: [].}

const
  alongLimit = 0.5
    ## a path is not made a segment if this share of it, or more, lies along stored sectors that are not segments
  triedPasses = 5 ## the passes tried for one that can be cut (no break between its ends)

type
  Unmade* = enum ## why a chosen path could not be made a segment
    unNotWhole = "no ride along it whole" ## every ride stops or breaks on it
    unShort = "too short once cut"
    unAlongClimb = "along a climb"
    unFewRides = "too few rides on the route cut"
      ## each ride tried was not like the others

  Found* = object ## what was done
    made*: int ## segments made, of paths newly chosen
    unmade*: array[Unmade, int]
      ## paths newly chosen that could not be made segments, by why
    efforts*: int ## on the segments made
    dropped*: int ## segments deleted, their paths no longer chosen

  Cut = object
    route: Path
    leadIn, leadOut: seq[tuple[lon, lat: float]]

func cutOf(track: Track, p: Pass): Option[Cut] =
  ## The pass cut from its ride: none if the ride has a break between its ends, or no line there.
  for stretch in track:
    if stretch.len == 0 or int64(stretch[0].t) > p.start or
        int64(stretch[^1].t) < p.finish:
      continue
    var cut: Cut
    for c in stretch:
      let t = int64(c.t)
      if t in p.leadIn .. p.start:
        cut.leadIn.add (c.lon, c.lat)
      if t in p.start .. p.finish:
        cut.route.lon.add c.lon
        cut.route.lat.add c.lat
      if t in p.finish .. p.leadOut:
        cut.leadOut.add (c.lon, c.lat)
    if cut.route.len >= 2:
      return some(cut)
  none(Cut)

func lengthOf(p: Path): float =
  for i in 1 ..< p.len:
    result += haversine(p.lon[i - 1], p.lat[i - 1], p.lon[i], p.lat[i])

func leadText(points: seq[tuple[lon, lat: float]]): Option[string] =
  ## A lead as a line ("LINESTRING(lon lat, ...)"); none if it has fewer than two points.
  if points.len < 2:
    return none(string)
  var parts: seq[string]
  for q in points:
    parts.add formatFloat(q.lon, ffDecimal, 7) & " " & formatFloat(q.lat, ffDecimal, 7)
  some("LINESTRING(" & parts.join(", ") & ")")

proc readRidden(st: Store): Ridden {.raises: [StoreError].} =
  ## The rides (not retired) as blocks of coarse cells.
  var visits: seq[Visit]
  timed "segments: read the visits":
    for v in st.db.query(
      tuple[activity: ActivityId, cell, tIn, tOut: int64],
      "select v.activity_id, v.cell, v.in_epoch, v.out_epoch from route_cell v join activity a on a.id = v.activity_id " &
        "order by v.activity_id, v.in_epoch",
    ):
      visits.add (v.activity, Cell(v.cell), v.tIn, v.tOut)
  timed "segments: blocks":
    result = blocksOf(visits)

proc makeSegment(
    st: Store, chosen: Candidate, passes: seq[Pass], rides: var Rides, found: var Found
): Option[Unmade] {.raises: [StoreError].} =
  ## The chosen path made a segment (inside the caller's transaction), or why it could not be.
  var tried = 0
  result = some(unNotWhole)
  for p in byMedian(passes):
    if tried == triedPasses:
      return
    inc tried
    var cut: Option[Cut]
    timed "segments: cut":
      cut = cutOf(readTrack(st.db, p.activity), p)
    if cut.isNone:
      continue
    let route = cut.get.route
    let length = lengthOf(route)
    if length < minLengthM:
      return some(unShort)
    var share: float
    timed "segments: along stored sectors":
      let near = st.sameWayNear(route)
      let segments = st.db.query(
        int64,
        "select sector_id from segment where sector_id in (select value from json_each(:near))",
        near = jsonList(near),
      ).toHashSet
      var others: seq[int64]
      for id in near:
        if id notin segments:
          others.add id
      share = st.alongShare(route, others)
    if share >= alongLimit:
      return some(unAlongClimb)
    let foundAt = st.db.scalar(
      int64, "select start_epoch from activity_all where id = :id", id = p.activity
    )
    var made: tuple[sector: int64, efforts: int]
    timed "segments: make and match":
      made = addMatched(st, maker(st), rides, length, foundAt, route)
    let ridden = st.db.scalar(
      int,
      "select count(distinct activity_id) from effort where sector_id = :sector",
      sector = made.sector,
    )
    if ridden < ladder[^1]:
      # (the ride it was cut from is not like the others: a detour, another line through a junction)
      st.deleteSectors(@[made.sector])
      result = some(unFewRides)
      continue
    st.db.execute(
      "insert into segment(sector_id, path, lead_in, lead_out) values " &
        "(:sector, :path, GeomFromText(:leadIn, 4326), GeomFromText(:leadOut, 4326))",
      sector = made.sector,
      path = keyOf(chosen.cells),
      leadIn = leadText(cut.get.leadIn),
      leadOut = leadText(cut.get.leadOut),
    )
    found.efforts += made.efforts
    return none(Unmade)

proc ensureSegments*(
    st: Store,
    progress: proc(done, total: int, soFar: Found) {.closure, raises: [].} = nil,
): Found {.raises: [StoreError].} =
  ## Choose the paths from all the rides, delete the segments of paths no longer chosen, and make segments of those
  ## newly chosen.
  let ridden = st.readRidden()
  var chosen: seq[Candidate]
  timed "segments: choose":
    chosen = chosenOf(ridden)
  let keys = jsonList(chosen.mapIt(keyOf(it.cells)))
  let stale = st.db.query(
    int64,
    """select g.sector_id from segment g join sector s on s.id = g.sector_id
        where not s.retired and g.path not in (select value from json_each(:keys))""",
    keys = keys,
  )
  st.writing:
    st.deleteSectors(stale)
    st.db.execute(
      "delete from segment_unmade where path not in (select value from json_each(:keys))",
      keys = keys,
    )
  result.dropped = stale.len
  let stored = st.db.query(string, "select path from segment").toHashSet
  var unmade: Table[string, int]
  for (path, n) in st.db.query(
    tuple[path: string, n: int], "select path, n_rides from segment_unmade"
  ):
    unmade[path] = n
  var todo: seq[Candidate]
  for c in chosen:
    let key = keyOf(c.cells)
    if key notin stored and unmade.getOrDefault(key, -1) != c.rides:
      todo.add c
  if todo.len == 0:
    return
  let starts = startsOf(ridden)
  var rides: Rides
  for k, c in todo:
    st.writing:
      let why = makeSegment(st, c, passesOf(c.cells, ridden, starts), rides, result)
      if why.isNone:
        inc result.made
        st.db.execute(
          "delete from segment_unmade where path = :path", path = keyOf(c.cells)
        )
      else:
        inc result.unmade[why.get]
        st.db.execute(
          "insert or replace into segment_unmade(path, n_rides) values (:path, :n)",
          path = keyOf(c.cells),
          n = c.rides,
        )
    if progress != nil:
      progress(k + 1, todo.len, result)

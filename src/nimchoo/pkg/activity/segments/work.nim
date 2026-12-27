## Bringing the segments up to date: the paths of cells chosen from all the rides (`detect.chosenOf`, the same whatever
## the order of the rides), and the stored segments made to match.  A segment whose path is no longer chosen is deleted
## (with its efforts), but one retired, or named by hand, is kept; a chosen path with no segment is made one, and one
## that cannot be made is remembered (`segment_unmade`) and tried again only when the number of rides along it changes.
## A ride added changes the choice only near where it went (and where what it changed was in the way of another), so an
## import changes a few segments, and finding them again from all the rides takes a fraction of a second.
##
## A segment's route is cut from one ride along its path (the pass of median length that has no break there: a ride with
## a detour is not taken), and the segment is matched
## against every ride already matched as it is made (`sectors/efforts.addMatched`).  It is kept only if at least the
## least of the `ladder` of rides have an effort on it (else the ride it was cut from is not like the others, and the
## next pass is tried), if it is `minLengthM` or more once cut, and unless half of it lies along a climb, or along a
## segment kept for its name (`overlap.alongShare`; the choice has dealt with the other segments).  Each path is one
## transaction, which looks first whether another process has made it.
##
## The cells are coarse (400 m), so a path's ends are known only to within a cell.  The route starts where the rides
## along the path come together in its first cell, and finishes where they part in its last: the ride it is cut from is
## followed out from the cell's edge as long as nearly all of them (`agreeShare`) passed within `agreeM` of it, and the
## gate is put `marginM` back from there, so that a ride turning in at the junction crosses it.  With the gates at the
## junctions, the segments either side of one meet there, and a short path is not shortened by two half cells.

import std/[algorithm, options, sequtils, sets, strutils, tables]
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
    ## a path is not made a segment if this share of it, or more, lies along climbs, or segments about as long that are
    ## kept for their names
  triedPasses = 5 ## the passes tried for one that can be cut (no break between its ends)
  agreeM = 25.0 ## a ride went through a point if it passed this near
  marginM = 50.0
    ## the gates are this far inside where the rides come together, so that a ride that turns in there crosses them
  agreeShare = 0.9
    ## the share of the rides along a path that must have gone through a point of an end cell for the segment to reach
    ## it

type
  Unmade* = enum ## why a chosen path could not be made a segment
    unNotWhole = "no ride along it whole" ## every ride stops or breaks on it
    unShort = "too short once cut"
    unAlong = "along a climb or a segment you named"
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

type
  Points = seq[tuple[t: int64, lon, lat: float]]

  End = object ## the rides along a path at one of its ends
    proj: Projection ## centred on the end's cell
    lines: seq[seq[XY]] ## each pass's line through the cell

func pointsIn(track: Track, a, b: int64, widened = false): Points =
  ## The positions of the ride from `a` to `b` (`widened`: and the one either side, so that a line through a cell
  ## reaches its edges).
  for stretch in track:
    for i, c in stretch:
      let t = int64(c.t)
      let next = i < stretch.high and int64(stretch[i + 1].t) in a .. b
      let last = i > 0 and int64(stretch[i - 1].t) in a .. b
      if t in a .. b or widened and (next or last):
        result.add (t, c.lon, c.lat)

func endOf(cell: Cell, lines: seq[Points]): End =
  result.proj = projection(cell.centre(bits).lon, cell.centre(bits).lat)
  for w in lines:
    result.lines.add w.mapIt(result.proj.project(it.lon, it.lat))

func agreed(e: End, lon, lat: float): bool =
  ## Whether `agreeShare` of the rides passed near the point (near their lines, as a device records sparsely on a
  ## straight).
  let x = e.proj.project(lon, lat)
  var n = 0
  for line in e.lines:
    if line.len == 1 and dist(x, line[0]) <= agreeM or
        line.len > 1 and pointLineDistance(x, line) <= agreeM:
      inc n
  float(n) >= agreeShare * float(e.lines.len)

func reached(outward: Points, e: End): Option[int64] =
  ## How far into an end cell the segment goes: the points of the ride it is cut from, from the cell's edge outward, are
  ## followed as long as nearly all the rides went the same way (`agreed`), and the end is `marginM` back from the
  ## last; none if that is not beyond the edge.
  var last = -1
  while last < outward.high and e.agreed(outward[last + 1].lon, outward[last + 1].lat):
    inc last
  var m = 0.0
  for i in countdown(last, 1):
    m +=
      haversine(outward[i].lon, outward[i].lat, outward[i - 1].lon, outward[i - 1].lat)
    if m >= marginM:
      return some(outward[i - 1].t)

func reach(track: Track, p: Pass, ins, outs: End): tuple[start, finish: int64] =
  ## Where the segment cut from the pass starts and finishes: where the rides come together in the first cell and part
  ## in the last (`reached`), not the cells' edges.
  var back = pointsIn(track, p.leadIn, p.start)
  back.reverse
  (
    reached(back, ins).get(p.start),
    reached(pointsIn(track, p.finish, p.leadOut), outs).get(p.finish),
  )

func cutOf(track: Track, p: Pass, start, finish: int64): Option[Cut] =
  ## The pass cut from its ride, from `start` to `finish`: none if the ride has a break between its ends, or no line
  ## there.
  for stretch in track:
    if stretch.len == 0 or int64(stretch[0].t) > start or int64(stretch[^1].t) < finish:
      continue
    var cut: Cut
    for c in stretch:
      let t = int64(c.t)
      if t in p.leadIn .. start:
        cut.leadIn.add (c.lon, c.lat)
      if t in start .. finish:
        cut.route.lon.add c.lon
        cut.route.lat.add c.lat
      if t in finish .. p.leadOut:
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
    st: Store,
    chosen: Candidate,
    keys: string,
    passes: seq[Pass],
    rides: var Rides,
    found: var Found,
): Option[Unmade] {.raises: [StoreError].} =
  ## The chosen path, one of `keys` (all of them, as JSON), made a segment (inside the caller's transaction), or why it
  ## could not be.
  var tried = 0
  result = some(unNotWhole)
  var ins, outs: End
  timed "segments: the ends":
    var lineIns, lineOuts: seq[Points]
    for q in passes:
      let track = readTrack(st.db, q.activity)
      lineIns.add pointsIn(track, q.leadIn, q.start, widened = true)
      lineOuts.add pointsIn(track, q.finish, q.leadOut, widened = true)
    ins = endOf(chosen.cells[0], lineIns)
    outs = endOf(chosen.cells[^1], lineOuts)
  for p in byMedian(passes):
    if tried == triedPasses:
      return
    inc tried
    var cut: Option[Cut]
    timed "segments: cut":
      let track = readTrack(st.db, p.activity)
      let (start, finish) = reach(track, p, ins, outs)
      cut = cutOf(track, p, start, finish)
    if cut.isNone:
      continue
    let route = cut.get.route
    let length = lengthOf(route)
    if length < minLengthM:
      return some(unShort)
    var share: float
    timed "segments: along stored sectors":
      var others: seq[int64]
        # (the climbs, and the segments kept for their names; the choice has dealt with the rest)
      for (id, named, lengthM) in st.db.query(
        (int64, bool, float),
        """select s.id, g.path is not null, s.length_m from sector s left join segment g on g.sector_id = s.id
            where g.path is null or s.manual and g.path not in (select value from json_each(:keys))""",
        keys = keys,
      ):
        # (a part of a segment named, or a route that has it as a part, is another segment: `detect`)
        if not named or areNearInLength(length, lengthM):
          others.add id
      share = st.alongShare(route, st.sameWayNear(route, others))
    if share >= alongLimit:
      return some(unAlong)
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
        where not s.retired and not s.manual and g.path not in (select value from json_each(:keys))""",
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
    let path = keyOf(c.cells)
    st.writing:
      if st.db.scalar(
        int, "select count(*) from segment where path = :path", path = path
      ) > 0:
        continue # (another process made it meanwhile)
      let why =
        makeSegment(st, c, keys, passesOf(c.cells, ridden, starts), rides, result)
      if why.isNone:
        inc result.made
        st.db.execute("delete from segment_unmade where path = :path", path = path)
      else:
        inc result.unmade[why.get]
        st.db.execute(
          "insert or replace into segment_unmade(path, n_rides) values (:path, :n)",
          path = path,
          n = c.rides,
        )
    if progress != nil:
      progress(k + 1, todo.len, result)

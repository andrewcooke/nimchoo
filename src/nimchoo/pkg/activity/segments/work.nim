## Bringing the segments up to date: the chains of cells ridden often (`detect.nim`, a pass for each limit of its `ladder`,
## the strongest first) that have not been looked at, each made
## a segment unless it is too short or half of it lies along a stored sector already (`overlap.alongShare`: a climb, or a
## segment found before), and looked at once (`segment_chain`).  Segments are made, never changed: a road ridden more
## often, or differently, gives new chains, of which those not along a segment already become segments.  But a segment
## found with a lower limit of rides (`segment.min_rides`) is replaced by a chain of a stronger pass that covers half of
## it or more (`overlap.coveredBy`): ridden more, a road cut into pieces when it was ridden a few times becomes one
## segment again, as it would be found anew.  (Climbs, and retired segments, are never replaced.)
##
## A segment's route is cut from one ride through its chain (the pass of median length that has no break there: a ride
## with a detour is not taken), from where it leaves the first cell to where it enters the last, and the segment is matched
## against every ride already matched as it is made (`sectors/efforts.addMatched`).  It is kept only if at least
## as many rides as its pass asked for have an effort on it: else the ride it was cut from is not like the others, and the next pass is
## tried.  Each chain is one transaction.

import std/[options, sequtils, sets, strutils]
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
    ## a chain is not made a segment if this share of it, or more, lies along stored sectors
  triedPasses = 5 ## the passes tried for one that can be cut (no break between its ends)

type
  Found* = object ## what was done
    chains*: int ## chains looked at
    segments*: int ## made of them
    efforts*: int ## on the segments made
    replaced*: int ## segments deleted, as a segment made covers them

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
    st: Store,
    chain: Chain,
    passes: seq[Pass],
    minRides: int,
    rides: var Rides,
    found: var Found,
) {.raises: [StoreError].} =
  ## The chain as a segment, if it can be cut and is not along stored sectors (inside the caller's transaction).
  var tried = 0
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
      return
    var covered: seq[int64]
    var share: float
    timed "segments: along stored sectors":
      let near = st.sameWayNear(route)
      let weaker = st.db.query(
        int64,
        """select g.sector_id from segment g join sector s on s.id = g.sector_id
            where g.min_rides < :minRides and not s.retired and g.sector_id in (select value from json_each(:near))""",
        minRides = minRides,
        near = jsonList(near),
      )
      covered = st.coveredBy(route, weaker, alongLimit)
      share = st.alongShare(route, near.filterIt(it notin covered))
    if share >= alongLimit:
      return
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
    if ridden < minRides:
      # (the ride it was cut from is not like the others: a detour, another line through a junction)
      st.deleteSectors(@[made.sector])
      continue
    st.deleteSectors(covered)
    st.db.execute(
      "insert into segment(sector_id, n_passes, min_rides, lead_in, lead_out) values " &
        "(:sector, :passes, :minRides, GeomFromText(:leadIn, 4326), GeomFromText(:leadOut, 4326))",
      sector = made.sector,
      passes = passes.len,
      minRides = minRides,
      leadIn = leadText(cut.get.leadIn),
      leadOut = leadText(cut.get.leadOut),
    )
    inc found.segments
    found.efforts += made.efforts
    found.replaced += covered.len
    return

proc ensureSegments*(
    st: Store,
    progress: proc(done, total: int, soFar: Found) {.closure, raises: [].} = nil,
): Found {.raises: [StoreError].} =
  ## Look at the chains not yet looked at, a pass for each limit of the `ladder` in turn, and make the segments of them.
  let rides0 = st.readRidden()
  var seen = st.db.query(string, "select chain from segment_chain").toHashSet
  var todo: seq[tuple[chain: Chain, minRides: int]]
  for minRides in ladder:
    var chains: seq[Chain]
    timed "segments: chains":
      chains = chainsOf(rides0, minRides)
    for c in chains:
      if c.lengthM >= minLengthM and not seen.containsOrIncl(keyOf(c)):
        todo.add (c, minRides)
          # (a chain the same at a lower limit is looked at once, at the higher)
  if todo.len == 0:
    return
  let starts = startsOf(rides0)
  var rides: Rides
  for k, (c, minRides) in todo:
    let key = keyOf(c)
    st.writing:
      let done = st.db.scalar(
        int, "select count(*) from segment_chain where chain = :key", key = key
      )
      if done == 0:
        makeSegment(st, c, passesOf(c, rides0, starts), minRides, rides, result)
        st.db.execute("insert into segment_chain(chain) values (:key)", key = key)
        inc result.chains
    if progress != nil:
      progress(k + 1, todo.len, result)

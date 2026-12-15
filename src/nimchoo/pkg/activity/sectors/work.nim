## Bringing the sectors up to date: the chains of cells ridden often (`detect.nim`) that have not been looked at, each made
## a sector unless it is too short or half of it lies along a stored segment already (`overlap.alongShare`: a climb, or a
## sector found before), and looked at once (`sector_chain`).  Sectors are only made, never changed: a road ridden more
## often, or differently, gives new chains, of which those not along a sector already become sectors.
##
## A sector's route is cut from one ride through its chain (the pass of median length that has no break there: a ride
## with a detour is not taken), from where it leaves the first cell to where it enters the last, and the sector is matched
## against every ride already matched as it is made (`segments/efforts.addMatched`).  It is kept only if at least
## `minRides` rides have an effort on it: else the ride it was cut from is not like the others, and the next pass is
## tried.  Each chain is one transaction.

import std/[options, sets, strutils]
import ../../../core/[errors, ids]
import ../../library/geo/[cells, geo]
import ../../library/profiling/profiling
import ../../library/ride/coord
import ../../resource/db/[statement, store]
import ../../spine/series/stored as series
import ../segments/[efforts, make, match, overlap]
import ./detect

{.push raises: [].}

const
  alongLimit = 0.5
    ## a chain is not made a sector if this share of it, or more, lies along stored segments
  triedPasses = 5 ## the passes tried for one that can be cut (no break between its ends)

type
  Found* = object ## what was done
    chains*: int ## chains looked at
    sectors*: int ## made of them
    efforts*: int ## on the sectors made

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
  timed "sectors: read the visits":
    for v in st.db.query(
      tuple[activity: ActivityId, cell, tIn, tOut: int64],
      "select v.activity_id, v.cell, v.in_epoch, v.out_epoch from route_cell v join activity a on a.id = v.activity_id " &
        "order by v.activity_id, v.in_epoch",
    ):
      visits.add (v.activity, Cell(v.cell), v.tIn, v.tOut)
  timed "sectors: blocks":
    result = blocksOf(visits)

proc makeSector(
    st: Store, chain: Chain, passes: seq[Pass], rides: var Rides, found: var Found
) {.raises: [StoreError].} =
  ## The chain as a sector, if it can be cut and is not along stored segments (inside the caller's transaction).
  var tried = 0
  for p in byMedian(passes):
    if tried == triedPasses:
      return
    inc tried
    var cut: Option[Cut]
    timed "sectors: cut":
      cut = cutOf(readTrack(st.db, p.activity), p)
    if cut.isNone:
      continue
    let route = cut.get.route
    let length = lengthOf(route)
    if length < minLengthM:
      return
    var share: float
    timed "sectors: along stored segments":
      share = st.alongShare(route)
    if share >= alongLimit:
      return
    let foundAt = st.db.scalar(
      int64, "select start_epoch from activity_all where id = :id", id = p.activity
    )
    var made: tuple[segment: int64, efforts: int]
    timed "sectors: make and match":
      made = addMatched(st, maker(st), rides, length, foundAt, route)
    let ridden = st.db.scalar(
      int,
      "select count(distinct activity_id) from effort where segment_id = :segment",
      segment = made.segment,
    )
    if ridden < minRides:
      # (the ride it was cut from is not like the others: a detour, another line through a junction)
      st.deleteSegments(@[made.segment])
      continue
    st.db.execute(
      "insert into sector(segment_id, n_passes, lead_in, lead_out) values " &
        "(:segment, :passes, GeomFromText(:leadIn, 4326), GeomFromText(:leadOut, 4326))",
      segment = made.segment,
      passes = passes.len,
      leadIn = leadText(cut.get.leadIn),
      leadOut = leadText(cut.get.leadOut),
    )
    inc found.sectors
    found.efforts += made.efforts
    return

proc ensureSectors*(
    st: Store,
    progress: proc(done, total: int, soFar: Found) {.closure, raises: [].} = nil,
): Found {.raises: [StoreError].} =
  ## Look at the chains not yet looked at, and make the sectors of them.
  let rides0 = st.readRidden()
  var chains: seq[Chain]
  timed "sectors: chains":
    chains = chainsOf(rides0)
  let seen = st.db.query(string, "select chain from sector_chain").toHashSet
  var todo: seq[Chain]
  for c in chains:
    if c.lengthM >= minLengthM and keyOf(c) notin seen:
      todo.add c
  if todo.len == 0:
    return
  let starts = startsOf(rides0)
  var rides: Rides
  for k, c in todo:
    let key = keyOf(c)
    st.writing:
      let done = st.db.scalar(
        int, "select count(*) from sector_chain where chain = :key", key = key
      )
      if done == 0:
        makeSector(st, c, passesOf(c, rides0, starts), rides, result)
        st.db.execute("insert into sector_chain(chain) values (:key)", key = key)
        inc result.chains
    if progress != nil:
      progress(k + 1, todo.len, result)

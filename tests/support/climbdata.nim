## Made-up rides for tests of the climbs: along one road on the equator (1 km flat, 3 km up at 4 %, then flat), a point
## a second, put into a database as an import would (the coordinates, the stretches, the route and the cells the ride
## went through: a ride without its cells is not found by the climbs, as with the importer).

import std/[math, options, os, strutils]
import nimchoo/core/[errors, ids]
import nimchoo/pkg/library/near/near
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/ui/units
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/importer/visits
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/[steps, values]
import nimchoo/pkg/activity/altitude/[rules, stored]
import nimchoo/pkg/activity/climbs/[command, params, work]
import nimchoo/pkg/activity/sectors/[efforts, found, kindcommand]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ./arrays

const metre* = 360.0 / (2.0 * PI * 6_371_008.8)
  # degrees of longitude per metre at the equator

let dir* = getTempDir() / "nch-test-climbs-work"

func altitude*(x: float): float =
  ## The road: 1 km flat, 3 km up at 4 % (120 m), then flat.
  if x < 1000.0:
    100.0
  elif x < 4000.0:
    100.0 + (x - 1000.0) * 0.04
  else:
    220.0

proc fresh*(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

proc addRide*(
    s: Session,
    user: string,
    tag: string,
    startT: int,
    speed: float,
    xs: seq[float],
    withAltitude = true,
    northM = 0.0,
    breaksAfter: seq[int] = @[],
    withTerrain = true,
    ys: seq[float] = @[],
) =
  ## A ride along the road: the places it passes in turn (metres east), a point a second, in one stretch of riding;
  ## `northM` north of the equator, or each `ys` (metres) north, to leave the road.  After the points whose index is in
  ## `breaksAfter` the timer is stopped for a minute (the rider is carried on to the next place): a new stretch.  With
  ## `withTerrain` the heights of the ground are stored too (the road's own: so the ride's altitude is the road's), as
  ## an import would.
  let u = s.db.scalar(int64, "select id from user where name = :name", name = user)
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :sha256, 0)",
    userId = u,
    name = tag,
    sha256 = tag,
  )
  let f = s.db.scalar(int64, "select max(id) from file")
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) values (:fileId, 0, :startT, :endT, :startT, :endT)",
    fileId = f,
    startT = startT,
    endT = startT + 10000,
  )
  let a = s.db.scalar(int64, "select max(id) from activity")
  var wkt: seq[string]
  var coords: seq[Coord]
  var alts: seq[Option[float]]
  var t = startT
  var stretches: seq[(int, int)] # (start, end) times of each stretch
  var since = startT
  doAssert ys.len in [0, xs.len], "a north for each east"
  for i, x in xs:
    let y =
      if ys.len > 0:
        ys[i]
      else:
        northM
    coords.add Coord(t: UnixTime(t), lon: x * metre, lat: y * metre)
    alts.add (if withAltitude: some(altitude(x)) else: none(float))
    wkt.add formatFloat(x * metre, ffDecimal, 9) & " " &
      formatFloat(y * metre, ffDecimal, 9)
    if i in breaksAfter:
      stretches.add (since, t)
      t += 60
      since = t
    else:
      inc t
  stretches.add (since, t - 1)
  s.db.putTrack(a, coords, alts)
  if withTerrain and coords.len > 0:
    var heights: seq[Sample]
    for i, c in coords:
      heights.add (c.t, altitude(xs[i]))
    writeHeights(s.db, ActivityId(a), coords[0].t, heights)
  for v in visitsOf(coords):
    s.db.execute(
      "insert into route_cell(activity_id, cell, in_epoch, out_epoch) values (:activityId, :cell, :tIn, :tOut)",
      activityId = a,
      cell = int64(v.cell),
      tIn = int64(v.tIn),
      tOut = int64(v.tOut),
    )
  # the riding, and a break (by hand: the stretches are apart) between each stretch and the next
  s.db.execute(
    "update activity_all set riding_start_epoch = :s, riding_end_epoch = :e where id = :a",
    s = stretches[0][0],
    e = stretches[^1][1],
    a = a,
  )
  for k in 1 .. stretches.high:
    s.db.execute(
      "insert into ride_break(activity_id, start_epoch, end_epoch, kind) values (:activityId, :s, :e, 'manual')",
      activityId = a,
      s = stretches[k - 1][1],
      e = stretches[k][0],
    )
  s.db.execute(
    "insert into route(activity_id, geom) values (:activityId, GeomFromText(:wkt, 4326))",
    activityId = a,
    wkt = "MULTILINESTRING((" & wkt.join(", ") & "))",
  )

func eastbound*(speed: float, from0 = -500.0, to0 = 6500.0): seq[float] =
  var x = from0
  while x <= to0:
    result.add x
    x += speed

proc another*(s: Session): Session =
  ## A second connection to the same database, as another `nch` running at the same time would have.
  openSession(s.path, allFragments, access = allAccess, extensions = extensions)

proc workOut*(
    s: Session,
    progress: proc(done, total: int, soFar: Worked) {.closure, raises: [].} = nil,
): Worked =
  ## As the import does: the rides matched to the sectors there are (`efforts`), then their climbs found.
  discard ensureEfforts(s)
  ensureClimbs(s, progress)

func climbCriteria*(
    names: seq[string] = @[],
    ridden = false,
    start = none(Locus),
    passes = none(Locus),
    radius = none(Distance),
    ranges: seq[ValueRange] = @[],
    retired = false,
    invert = false,
    categories: seq[Category] = @[],
    duplicates = false,
): ClimbCriteria =
  ## The criteria of `nch climbs`, as its options give them, written flat.
  ClimbCriteria(
    sector: SectorCriteria(
      names: names,
      ridden: ridden,
      start: start,
      passes: passes,
      radius: radius,
      ranges: ranges,
      retired: retired,
      invert: invert,
    ),
    own: ClimbOwn(categories: categories, duplicates: duplicates),
  )

proc foundClimbs*(
    s: Session, c: ClimbCriteria, among = amEvery, also = false
): Found {.raises: [StoreError].} =
  ## The climbs the criteria find, in the default order, as `nch climbs` finds them.
  foundIn(s, climbCommand, c, among, also)

## A ride's ascent: the height it climbed, worked out from its altitude (`blend`).  The altitude keeps the device's detail
## below `sigmaM`, its noise too, so it is smoothed once more, by a Gaussian of `ascentSigmaM` over the steps, before its
## rises are added up (within each stretch of riding, never across a break).  The running total, at each step with its
## time (`climbing`), is how much a part of the ride climbed (the best times over a height climbed).
##
## There is no right amount: the ascent falls steadily as the smoothing grows (a road climbs at every scale), and a terrain
## model alone, unsmoothed, gives about three times the device's.  10 m is where, on short rides, the steep fall from the
## noise gives way to the slower one from the road (measured 2026-12-06 on six rides: Farellones and back, 1391 m unsmoothed,
## 1330 m at 10 m, 1194 m at 80 m).
##
## Stored (`ride_ascent`), because working it out takes about 3.4 ms a ride and a search by it looks at every ride (3.9 s
## for 1,121: too slow to wait for at every `--ascent 2000m..`): `fillAscents`, after an import, works out every ride that
## has terrain heights and no ascent.  To change how it is worked out, add a fragment that empties `ride_ascent`.
##
## Offered as the SQL function `ascent_m(activity_id)` (`db/functions`): the stored figure, else worked out (a ride whose
## terrain heights came after the last import's step), null for a ride whose heights of the ground have not been stored;
## and as the value `ascent` of the activities (`subject/values`), the SQL over the activity `a`.

import std/options
import ../../../core/[errors, extension, ids, markup]
import ../../resource/db/[functions, sqltext, statement, store]
import ../../spine/series/stored as series
import ../../registry/subject/values
import ./[blend, profile]

{.push raises: [].}

const ascentSigmaM = 10.0
  ## the scale (metres along the ground) of the smoothing before the rises are added up

func isNaN(x: float): bool =
  x != x

type Climbed* = object ## the height climbed since the start of a ride, at an instant
  t*: float ## Unix seconds
  climbedM*: float

func runningRises*(elev: openArray[float]): seq[float] =
  ## After each step, the rises added up so far, from one step to the next that has an altitude (NaN: none, skipped).
  var last = NaN
  var total = 0.0
  for x in elev:
    if not x.isNaN:
      if not last.isNaN and x > last:
        total += x - last
      last = x
    result.add total

func rises*(elev: openArray[float]): float =
  ## The rises added up (`runningRises`, all of them).
  let running = runningRises(elev)
  if running.len == 0:
    0.0
  else:
    running[^1]

proc climbing*(
    db: DbConn, id: ActivityId
): Option[seq[Climbed]] {.raises: [StoreError].} =
  ## The height the activity has climbed since its start, at each step of its profile (`profile.stepM`), in time order:
  ## the stretches of riding one after another, nothing climbed across a break; the last is its ascent.  None until the
  ## heights of the ground are stored for it.
  let profiles = rideProfiles(db, id, readTrack(db, id))
  if profiles.isNone:
    return none(seq[Climbed])
  var climbed: seq[Climbed]
  var before = 0.0
  for p in profiles.get:
    let running = runningRises(smoothed(p.elev, ascentSigmaM))
    for i, r in running:
      climbed.add Climbed(t: p.t[i], climbedM: before + r)
    if running.len > 0:
      before += running[^1]
  some(climbed)

proc ascentOf(db: DbConn, id: ActivityId): Option[float] {.raises: [StoreError].} =
  ## The height the activity climbed, in metres; none until the heights of the ground are stored for it.
  let climbed = climbing(db, id)
  if climbed.isNone:
    none(float)
  elif climbed.get.len == 0:
    some(0.0)
  else:
    some(climbed.get[^1].climbedM)

proc ascentFigure(
    db: DbConn, id: int64
): Option[float] {.nimcall, raises: [StoreError].} =
  let stored = db.queryOne(
    float, "select ascent_m from ride_ascent where activity_id = :id", id = id
  )
  if stored.isSome:
    stored
  else:
    ascentOf(db, ActivityId(id))

proc fillAscents*(
    db: DbConn, progress: proc(done, total: int) {.closure, raises: [].}
): int {.raises: [StoreError].} =
  ## Work out and store the ascent of every activity that has terrain heights and no ascent, saying how far it has got
  ## after each; how many were looked at.  One stored meanwhile by another `nch` is kept (it is the same).
  let ids = db.query(
    int64,
    "select t.activity_id from terrain t where not exists (select 1 from ride_ascent r where r.activity_id = t.activity_id) order by t.activity_id",
  )
  for i, id in ids:
    let a = ascentOf(db, ActivityId(id))
    doAssert a.isSome, "an activity with terrain heights has an ascent"
    db.execute(
      "insert into ride_ascent(activity_id, ascent_m) values (:id, :ascent) on conflict (activity_id) do nothing",
      id = id,
      ascent = a.get,
    )
    progress(i + 1, ids.len)
  ids.len

func ascentValue(): Value =
  Value(
    subject: "activities",
    name: "ascent",
    quantity: quHeight,
    descending: true,
    help: ~"the height climbed (none until the ride's heights of the ground are stored)",
    first: ~"the most climbed first",
    total: toSum,
    shown: false,
    sql: sqlOf("ascent_m(a.id)"),
  )

proc contributions*(): seq[Contribution] =
  ## The function `ascent_m` and the value `ascent`.
  @[
    contribute(sqlFunctionPoint, SqlFunction(name: "ascent_m", figure: ascentFigure)),
    contribute(valuePoint, ascentValue()),
  ]

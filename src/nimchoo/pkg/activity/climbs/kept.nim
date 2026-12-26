## What `climbs` keeps up to date (the point `upkeep/tasks`): `climbs`, the climbs of every activity not yet looked at
## (after `terrain`, as they are found on the altitude, and `efforts`, which says the stored climbs a ride went over),
## and `climb-names`, the names of the climbs that have none (after `climbs`).  Two tasks, as two steps of `nch climbs`:
## a climb that is not named cannot be asked for by name, and naming needs the names of places, which may wait for a
## download when the climbs need not.  An import runs both, so that the wait is there and not at the first `nch climbs`
## or `nch map` after it; what reads the climbs asks for them first (it is idempotent: a second pass looks at nothing).
## A landmark made or deleted forgets the names of the climbs that top out in it (`climbNamesChange`, to
## `names/landmarks`), and `climb-names` makes them again.

import ../../../core/[errors, line, markup]
import ../../library/ui/[units, vocabulary]
import ../../resource/db/[statement, store]
import ../../spine/user/session
import ../../reference/names/changes
import ../../registry/upkeep/[step, upkeep]
import ../sectors/edit
import ./[naming, report, work]

{.push raises: [].}

proc workOutClimbs(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Find the climbs of every activity not yet looked at, the line of `climbingProgress` following it.
  let worked = ensureClimbs(
    st,
    proc(done, total: int, soFar: Worked) {.closure, raises: [].} =
      ctx.show(climbingProgress(done, total, soFar)),
  )
  if worked.activities > 0:
    let all = worked.activities
    result.add StepReport(line: progressLine(climbingProgress(all, all, worked), true))
  if worked.waiting > 0:
    let rides = counted(worked.waiting, "activity", "activities")
    result.add StepReport(
      kind: rkWarning, line: ~"the climbs of {rides} wait for the heights of the ground"
    )
  if worked.unmatched > 0:
    let rides = counted(worked.unmatched, "activity", "activities")
    result.add StepReport(
      kind: rkWarning,
      line:
        ~"the climbs of {rides} wait for them to be matched to the climbs and segments",
    )

const climbsTask* = Upkeep(
  name: "climbs",
  needs: @["terrain", "efforts"],
  keeps: @["climb", "climbs_done", "sector", "sector_gate_cell", "effort"],
  run: workOutClimbs,
  failed: "the climbs of the activities not looked at could not be worked out",
) ## the climbs of the activities not yet looked at

proc nameTheClimbs(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Name the climbs that have no name yet (`nameClimbs`).
  let named = nameClimbs(ctx.g, st, ctx.command, ctx.say)
  if named.named > 0:
    let n = named.named
    result.add StepReport(
      line: progressLine(progress("naming", "named", n, n, "climb", "climbs"), true)
    )

const climbNamesTask* = Upkeep(
  name: "climb-names",
  needs: @["climbs"],
  keeps: @["sector", "sector_name_number"],
  run: nameTheClimbs,
  failed: "the climbs that have no name could not be named",
) ## the names of the climbs that have none

proc forgetClimbNames(
    st: Store, lon, lat, radiusM: float
) {.nimcall, raises: [StoreError].} =
  ## The climbs whose top is in the circle lose the names the program found (a landmark holding the top names the climb:
  ## `names/climb.nim`, by the same distance); a name given by hand stays.
  forgetFoundNames(
    st,
    st.db.query(
      int64,
      """select s.id from sector s join climb c on c.sector_id = s.id
        where haversine_m(:lon, :lat, ST_X(EndPoint(s.route)), ST_Y(EndPoint(s.route))) <= :radiusM""",
      lon = lon,
      lat = lat,
      radiusM = radiusM,
    ),
  )

const climbNamesChange* = LandmarkChange(forget: forgetClimbNames, task: "climb-names")
  ## a landmark made or deleted: the names of the climbs that top out in it

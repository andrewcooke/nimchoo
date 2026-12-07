## What `climbs` keeps up to date (the point `upkeep/tasks`): `climbs`, the climbs of every activity not yet looked at
## (after `terrain`: they are found on the altitude), and `climb-names`, the names of the climbs that have none (after
## `climbs`).  Two tasks, as two steps of `nch climbs`: a climb that is not named cannot be asked for by name, and naming
## needs the names of places, which may wait for a download when the climbs need not.  An import runs both, so that the
## wait is there and not at the first `nch climbs` or `nch map` after it; what reads the climbs asks for them first (it is
## idempotent: a second pass looks at nothing).

import std/strformat
import ../../../core/[errors, line]
import ../../library/ui/units
import ../../spine/upkeep/[step, upkeep]
import ../../spine/user/session
import ./[naming, report, work]

{.push raises: [].}

proc workOutClimbs(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Find the climbs of every activity not yet looked at, the two lines of `climbingLines` following it.
  let worked = ensureClimbs(
    st,
    proc(done, total: int, soFar: Worked) {.closure, raises: [].} =
      ctx.show(climbingLines(done, total, soFar), false),
  )
  if worked.activities > 0:
    ctx.show(climbingLines(worked.activities, worked.activities, worked), true)
    result.add StepReport(text: fmt"climbs for {workedText(worked)}")
  if worked.waiting > 0:
    let rides = counted(worked.waiting, "activity", "activities")
    result.add StepReport(
      text: fmt"the climbs of {rides} wait for the heights of the ground",
      style: styleName"warn",
    )

const climbsTask* = Upkeep(
  name: "climbs",
  needs: @["terrain"],
  run: workOutClimbs,
  failed: "the climbs of the activities not looked at could not be worked out",
) ## the climbs of the activities not yet looked at

proc nameTheClimbs(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Name the climbs that have no name yet (`nameClimbs`).
  let named = nameClimbs(ctx.g, st, ctx.command, ctx.say)
  if named.named + named.nothing > 0:
    let climbs = counted(named.named + named.nothing, "climb", "climbs")
    result.add StepReport(
      text:
        fmt"named {climbs}: {count(named.named)} with a name, {count(named.nothing)} with none near"
    )

const climbNamesTask* = Upkeep(
  name: "climb-names",
  needs: @["climbs"],
  run: nameTheClimbs,
  failed: "the climbs that have no name could not be named",
) ## the names of the climbs that have none

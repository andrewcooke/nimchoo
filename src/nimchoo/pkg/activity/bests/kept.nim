## What `bests` keeps up to date (the point `upkeep/tasks`): `bests`, the best times of every activity not yet looked
## at (after `terrain`: the heights climbed are worked out from the altitude).  An import runs it; the summary asks for
## it before it shows the bests.

import std/strformat
import ../../../core/[errors, line, markup]
import ../../library/ui/units
import ../../spine/user/session
import ../../registry/upkeep/[step, upkeep]
import ./work

{.push raises: [].}

func bestsLines(done, total: int): seq[Line] =
  ## The line that follows the work: "bests 120 / 1,114 activities".
  let (d, t) = (count(done), count(total))
  @[~"<em bests {d}> / {t} activities"]

proc workOutBests(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Work out the best times of every activity not yet looked at, the line of `bestsLines` following it.
  let done = ensureBests(
    st,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(bestsLines(done, total), false),
  )
  if done.rides > 0:
    ctx.show(bestsLines(done.rides, done.rides), true)
    result.add StepReport(
      text: "best times of " & counted(done.rides, "activity", "activities")
    )
  if done.waiting > 0:
    let rides = counted(done.waiting, "activity", "activities")
    result.add StepReport(
      kind: rkWarning,
      text: fmt"the best times of {rides} wait for the heights of the ground",
      style: styleName"warn",
    )

const bestsTask* = Upkeep(
  name: "bests",
  needs: @["terrain"],
  run: workOutBests,
  failed: "the best times of the activities not looked at could not be worked out",
) ## the best times of the activities not yet looked at

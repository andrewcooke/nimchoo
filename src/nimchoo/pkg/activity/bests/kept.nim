## What `bests` keeps up to date (the point `upkeep/tasks`): `bests`, the best times of every activity not yet looked
## at (after `terrain`: the heights climbed are worked out from the altitude).  An import runs it; the summary asks for
## it before it shows the bests.

import ../../../core/[errors, line, markup]
import ../../library/ui/[units, vocabulary]
import ../../spine/user/session
import ../../registry/upkeep/[step, upkeep]
import ./work

{.push raises: [].}

func bestsLines(done, total: int): seq[Line] =
  ## The line that follows the work (`progressLine`): "finding the best times of 120 / 1,114 activities".
  @[progressLine("finding the best times of", done, total, "activity", "activities")]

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
    let rides = counted(done.rides, "activity", "activities")
    result.add StepReport(line: ~"found the best times of {rides}")
  if done.waiting > 0:
    let rides = counted(done.waiting, "activity", "activities")
    result.add StepReport(
      kind: rkWarning,
      line: ~"the best times of {rides} wait for the heights of the ground",
    )

const bestsTask* = Upkeep(
  name: "bests",
  needs: @["terrain"],
  keeps: @["best", "bests_done"],
  run: workOutBests,
  failed: "the best times of the activities not looked at could not be worked out",
) ## the best times of the activities not yet looked at

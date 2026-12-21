## What `bests` keeps up to date (the point `upkeep/tasks`): `bests`, the best times of every activity not yet looked
## at (after `terrain`: the heights climbed are worked out from the altitude).  An import runs it; the summary asks for
## it before it shows the bests.

import ../../../core/[errors, line, markup]
import ../../library/ui/[units, vocabulary]
import ../../spine/user/session
import ../../registry/upkeep/[step, upkeep]
import ./work

{.push raises: [].}

func bestsProgress(n, total: int): Progress =
  ## "finding the best times of 120/1,114 activities" (`progressLine`).
  progress(
    "finding the best times of", "found the best times of", n, total, "activity",
    "activities",
  )

proc workOutBests(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Work out the best times of every activity not yet looked at, the line of `bestsProgress` following it.
  let done = ensureBests(
    st,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(bestsProgress(done, total)),
  )
  if done.rides > 0:
    let all = done.rides + done.waiting
    result.add StepReport(line: progressLine(bestsProgress(done.rides, all), true))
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

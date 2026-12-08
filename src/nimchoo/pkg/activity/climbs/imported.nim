## The climbs of the new activities are made the climbs selection, as the activities are made the activities': what
## `climbs` does once an import has finished (the point `importer/after`).  The climbs have been worked out and named by
## then (`kept.nim`, the point `upkeep/tasks`, which the import runs first).

import std/strformat
import ../../../core/[errors, ids]
import ../../library/ui/vocabulary
import ../../spine/importer/after
import ../../spine/user/session
import ../../registry/upkeep/step
import ./[attempts, chosen]

{.push raises: [].}

proc selectClimbs(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## The climbs of the new activities are the climbs selection (if they went up none, it is empty); an import that
  ## added nothing leaves it as it was.
  if ids.len == 0:
    return
  let chosen = climbsOfActivities(st, ids)
  st.replaceClimbSelection(chosen)
  @[
    StepReport(
      text:
        case chosen.len
        of 0:
          "selected no climbs (the new activities went up none)"
        of 1:
          "selected the climb of the new activities"
        else:
          fmt"selected the {chosen.len} climbs of the new activities",
      style: selectedStyle,
    )
  ]

let selectNewClimbs* = AfterImport(
  run: selectClimbs, failed: "the climbs of the new activities could not be selected"
) ## after an import: the climbs of the activities it made are the climbs selection

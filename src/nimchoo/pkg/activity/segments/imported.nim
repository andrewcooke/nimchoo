## The segments of the new activities are made the segments selection, as their climbs are made the climbs': what
## `segments` does once an import has finished (the point `importer/after`).  The segments have been found, matched and
## named by then (`kept.nim`, the point `upkeep/tasks`, which the import runs first).

import ../../../core/[errors, ids]
import ../../library/ui/[units, vocabulary]
import ../../spine/importer/after
import ../../spine/user/session
import ../../registry/upkeep/step
import ../sectors/chosen
import ./sectorkind

{.push raises: [].}

proc selectSegments(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## The segments of the new activities are the segments selection (if they rode none, it is empty); an import that
  ## added nothing leaves it as it was.
  if ids.len == 0:
    return
  let chosen = ofActivities(st, segmentKind, ids)
  st.replaceSelection(segmentKind, chosen)
  @[
    StepReport(
      text:
        case chosen.len
        of 0:
          "selected no segments (the new activities rode none)"
        of 1:
          "selected the segment of the new activities"
        else:
          "selected the " & count(chosen.len) & " segments of the new activities",
      style: selectedStyle,
    )
  ]

let selectNewSegments* = AfterImport(
  run: selectSegments,
  failed: "the segments of the new activities could not be selected",
) ## after an import: the segments of the activities it made are the segments selection

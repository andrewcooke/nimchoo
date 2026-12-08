## The new activities become the selection: what `selection` does once an import has finished (the point
## `importer/after`), so that the commands that work on the selection are ready to use on the ride just imported.

import std/strformat
import ../../../core/[errors, ids]
import ../../library/ui/[units, vocabulary]
import ../importer/after
import ../user/session
import ../../registry/upkeep/step
import ./selection

{.push raises: [].}

proc selectImported(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError].} =
  if ids.len == 0:
    return # (an import that added nothing leaves the selection as it was)
  st.replaceSelection(ids)
  let what =
    if ids.len == 1:
      "the new activity"
    else:
      "the " & count(ids.len) & " new activities"
  @[StepReport(text: fmt"selected {what}", style: selectedStyle)]

let selectNewActivities* =
  AfterImport(run: selectImported, failed: "the new activities could not be selected")
  ## after an import: the activities it made are the selection

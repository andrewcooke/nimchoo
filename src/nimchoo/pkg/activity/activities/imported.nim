## The new activities become the selection, in the default order: what `activities` does once an import has finished
## (the point `importer/after`), so that the commands that work on the selection are ready to use on the ride just
## imported.

import std/strformat
import ../../../core/[errors, ids]
import ../../library/ui/[units, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/after
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/upkeep/step
import ./sorting

{.push raises: [].}

proc selectImported(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError].} =
  if ids.len == 0:
    return # (an import that added nothing leaves the selection as it was)
  st.replaceSelection(
    st.db.query(
      ActivityId,
      sqlOf(
        "select a.id from activity a where a.id in (select value from json_each(:ids)) order by "
      )
        .with("ids", jsonList(ids)) & activityOrderSql(defaultActivityOrder),
    )
  )
  let what =
    if ids.len == 1:
      "the new activity"
    else:
      "the " & count(ids.len) & " new activities"
  @[StepReport(text: fmt"selected {what}", style: selectedStyle)]

let selectNewActivities* =
  AfterImport(run: selectImported, failed: "the new activities could not be selected")
  ## after an import: the activities it made are the selection

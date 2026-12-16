## The climbs of the new activities are made the climbs selection, as the activities are made the activities': what
## `climbs` does once an import has finished (the point `importer/after`).  The climbs have been worked out and named by
## then (`kept.nim`, the point `upkeep/tasks`, which the import runs first).

import ../../../core/[errors, ids]
import ../../library/ui/[units, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/after
import ../../spine/user/session
import ../../registry/upkeep/step
import ../sectors/[chosen, sorting]
import ./[climbvalues, sectorkind]

{.push raises: [].}

proc selectClimbs(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## The climbs of the new activities are the climbs selection (if they went up none, it is empty); an import that
  ## added nothing leaves it as it was.
  if ids.len == 0:
    return
  let chosen = ofActivities(st, climbKind, ids)
  st.replaceSelection(
    climbKind,
    st.db.query(
      int64,
      sqlOf(
        "select s.id from sector s join climb c on c.sector_id = s.id where s.id in (select value from json_each(:ids)) order by "
      )
        .with("ids", jsonList(chosen)) & orderSql(climbKind, defaultClimbOrder),
    ),
  )
  @[
    StepReport(
      text:
        case chosen.len
        of 0:
          "selected no climbs (the new activities went up none)"
        of 1:
          "selected the climb of the new activities"
        else:
          "selected the " & count(chosen.len) & " climbs of the new activities",
      style: selectedStyle,
    )
  ]

let selectNewClimbs* = AfterImport(
  run: selectClimbs, failed: "the climbs of the new activities could not be selected"
) ## after an import: the climbs of the activities it made are the climbs selection

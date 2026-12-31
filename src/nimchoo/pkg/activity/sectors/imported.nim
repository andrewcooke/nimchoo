## The sectors of a kind that the new activities rode are made the kind's selection, as the activities are made the
## activities': done once an import has finished (the point `importer/after`).  The sectors have been found, matched and
## named by then (the point `upkeep/tasks`, which the import runs first).

import ../../../core/[errors, ids, line, markup]
import ../../library/ui/[units, vocabulary]
import ../../spine/importer/after
import ../../spine/user/session
import ../../registry/upkeep/step
import ./[chosen, kinds]

{.push raises: [].}

func selectNew*(k: SectorKind, rodeNone: string): AfterImport =
  ## After an import: the sectors of the kind that the new activities rode are its selection, in the kind's own order;
  ## if they rode none (said as `rodeNone`: "went up none") it is empty; an import that added nothing leaves it as it
  ## was.
  proc run(
      st: Session, ids: seq[ActivityId], ctx: StepContext
  ): seq[StepReport] {.raises: [StoreError, DownloadError].} =
    if ids.len == 0:
      return
    let chosen = ofActivities(st, k, ids)
    st.replaceSelection(k, chosen)
    let said =
      case chosen.len
      of 0:
        ~"selected no {k.name} (the new activities {rodeNone})"
      of 1:
        ~"selected the <{selectedStyle} {k.one}> of the new activities"
      else:
        ~"selected the <{selectedStyle} {count(chosen.len)} {k.name}> of the new activities"
    @[StepReport(line: said)]

  AfterImport(
    run: run, failed: "the " & k.name & " of the new activities could not be selected"
  )

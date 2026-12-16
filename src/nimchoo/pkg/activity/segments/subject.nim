## The segments as a subject (`subject/subjects`): the user's segments selection, which the views show (`nch map
## segments`).

import ../../../core/[errors, extension, markup]
import ../../spine/user/session
import ../../registry/subject/subjects
import ../sectors/chosen
import ./sectorkind

{.push raises: [].}

proc selected(st: Session): int {.raises: [StoreError].} =
  chosenOf(st, segmentKind).len

const segmentsSubject = Subject(
  name: "segments",
  summary: ~"the segments of the segments selection (an import selects those of the new activities)",
  selected: selected,
  emptyHint: ~"an import selects the segments of the new activities",
)

proc contribution*(): Contribution =
  ## The segments, offered to the subjects.
  contribute(subjectPoint, segmentsSubject)

## The climbs as a subject (`subject/subjects`): the user's climbs selection, which the views show with `nch map climbs` and
## `nch calendar climbs`.

import ../../../core/[errors, extension, markup]
import ../../spine/user/session
import ../../registry/subject/subjects
import ../sectors/chosen
import ./sectorkind

{.push raises: [].}

proc selected(st: Session): int {.raises: [StoreError].} =
  chosenOf(st, climbKind).len

const climbsSubject = Subject(
  name: "climbs",
  summary: ~"the climbs of the climbs selection (see `nch climbs --select`)",
  selected: selected,
  emptyHint: ~"see `nch climbs CRITERIA --select`",
)

proc contribution*(): Contribution =
  ## The climbs, offered to the subjects.
  contribute(subjectPoint, climbsSubject)

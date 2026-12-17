## The climbs as a subject (`subject/subjects`): the user's climbs selection, which the views show with `nch map climbs`,
## `nch calendar climbs` and `nch summary climbs` (one by one, with the efforts on each: `sectors/attemptsection`).

import std/options
import ../../../core/[errors, extension, markup]
import ../../spine/user/session
import ../../registry/subject/subjects
import ../sectors/[attemptsection, chosen]
import ../../view/summary/sections
import ./sectorkind

{.push raises: [].}

proc pick(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  pickSectors(st, climbKind)

proc these(st: Session, ids: seq[int64]): seq[Pick] {.nimcall, raises: [StoreError].} =
  sectorPicks(st, climbKind, ids)

proc selected(st: Session): int {.raises: [StoreError].} =
  chosenOf(st, climbKind).len

const climbsSubject = Subject(
  name: "climbs",
  summary: ~"the climbs of the climbs selection (see `nch climbs --select`)",
  selected: selected,
  pick: some(Picking(selection: pick, these: these)),
  emptyHint: ~"see `nch climbs CRITERIA --select`",
)

proc contributions*(): seq[Contribution] =
  ## The climbs, offered to the subjects, and their efforts to the summary of them.
  @[
    contribute(subjectPoint, climbsSubject),
    contribute(summarySectionPoint, attemptSection(climbKind)),
  ]

## The segments as a subject (`subject/subjects`): the user's segments selection, which the views show (`nch map
## segments`, and `nch summary segments`: one by one, with the efforts on each, `sectors/attemptsection`).

import std/options
import ../../../core/[errors, extension, markup]
import ../../spine/user/session
import ../../registry/subject/subjects
import ../sectors/[attemptsection, chosen]
import ../../view/summary/sections
import ./sectorkind

{.push raises: [].}

proc pick(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  pickSectors(st, segmentKind)

proc these(st: Session, ids: seq[int64]): seq[Pick] {.nimcall, raises: [StoreError].} =
  sectorPicks(st, segmentKind, ids)

proc selected(st: Session): int {.raises: [StoreError].} =
  chosenOf(st, segmentKind).len

const segmentsSubject = Subject(
  name: "segments",
  summary: ~"the segments of the segments selection (an import selects those of the new activities)",
  selected: selected,
  pick: some(Picking(selection: pick, these: these)),
  emptyHint: ~"an import selects the segments of the new activities",
)

proc contributions*(): seq[Contribution] =
  ## The segments, offered to the subjects, and their efforts to the summary of them.
  @[
    contribute(subjectPoint, segmentsSubject),
    contribute(summarySectionPoint, attemptSection(segmentKind)),
  ]

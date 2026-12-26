## The segments as a subject (`subject/subjects`): the user's segments selection, which the views show (`nch map
## segments`, and the summary: one by one, with the efforts on each, `sectors/attemptsection`).

import std/options
import ../../../core/[errors, extension, markup]
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]
import ../sectors/[attemptsection, chosen, mapinset, profilesection, sorting]
import ../../view/summary/sections
import ./[sectorkind, segmentvalues]

{.push raises: [].}

proc pick(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  pickSectors(st, segmentKind)

proc all(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  allSectors(st, segmentKind)

proc table(st: Session): Listed {.nimcall, raises: [StoreError].} =
  sectorTable(st, segmentKind, @[ridesValue()])

proc rank(
    st: Session, ids: seq[int64], order: Sorting
): seq[int64] {.nimcall, raises: [StoreError].} =
  rankSectors(st, segmentKind, ids, order)

func keys(all: seq[Value]): seq[SortKey] =
  keysOf(segmentValues(all))

proc selected(st: Session): seq[int64] {.raises: [StoreError].} =
  chosenOf(st, segmentKind)

const segmentsSubject = Subject(
  name: "segments",
  summary: ~"the segments of the segments selection (an import selects those of the new activities)",
  selected: selected,
  pick: some(
    Picking(
      selection: pick, all: all, table: table, sorts: Sorts(keys: keys, rank: rank)
    )
  ),
  emptyHint: ~"an import selects the segments of the new activities",
)

proc contributions*(): seq[Contribution] =
  ## The segments, offered to the subjects, and their efforts to the summary of them.
  @[
    contribute(subjectPoint, segmentsSubject),
    contribute(summarySectionPoint, sectorProfileSection(segmentKind)),
    contribute(summarySectionPoint, attemptSection(segmentKind)),
    contribute(summaryInsetPoint, sectorMapInset(segmentKind)),
  ]

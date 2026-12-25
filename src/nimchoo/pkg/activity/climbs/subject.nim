## The climbs as a subject (`subject/subjects`): the user's climbs selection, which the views show with `nch map climbs`,
## `nch calendar climbs` and the summary (one by one, with the efforts on each: `sectors/attemptsection`).

import std/options
import ../../../core/[errors, extension, markup]
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]
import ../sectors/[attemptsection, chosen, mapinset, profilesection, sorting]
import ../../view/summary/sections
import ./[climbvalues, sectorkind]

{.push raises: [].}

proc pick(
    st: Session, order: Option[Sorting]
): seq[Pick] {.nimcall, raises: [StoreError].} =
  pickSectors(st, climbKind, order)

proc all(
    st: Session, order: Option[Sorting]
): seq[Pick] {.nimcall, raises: [StoreError].} =
  allSectors(st, climbKind, order)

proc rank(
    st: Session, ids: seq[int64], order: Sorting
): seq[int64] {.nimcall, raises: [StoreError].} =
  rankSectors(st, climbKind, ids, order)

func keys(all: seq[Value]): seq[SortKey] =
  keysOf(climbValues(all))

proc selected(st: Session): seq[int64] {.raises: [StoreError].} =
  chosenOf(st, climbKind)

const climbsSubject = Subject(
  name: "climbs",
  summary: ~"the climbs of the climbs selection (see `nch climbs --select`)",
  selected: selected,
  pick: some(Picking(selection: pick, all: all, keys: keys, rank: rank)),
  emptyHint: ~"see `nch climbs CRITERIA --select`",
)

proc contributions*(): seq[Contribution] =
  ## The climbs, offered to the subjects, and their efforts to the summary of them.
  @[
    contribute(subjectPoint, climbsSubject),
    contribute(summarySectionPoint, sectorProfileSection(climbKind)),
    contribute(summarySectionPoint, attemptSection(climbKind)),
    contribute(summaryInsetPoint, sectorMapInset(climbKind)),
  ]

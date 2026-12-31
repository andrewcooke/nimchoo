## A kind of sector as a subject (`subject/subjects`): the user's selection of the kind, which the views show, and its
## sectors one by one, each said as its kind describes it (`kinds.describe`); with all else that a kind offers and
## that is the same for every kind (`sectorContributions`).

import std/[options, sequtils, strutils, tables]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/lookup/lookup
import ../../library/ui/vocabulary
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/after
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]
import ../../view/map/lines
import ../../view/summary/sections
import
  ./[
    attemptsection, chosen, imported, kinds, listing, mapinset, mapplaces,
    profilesection, sorting,
  ]

{.push raises: [].}

proc sectorPicks(
    st: Session, k: SectorKind, ids: seq[int64]
): seq[Pick] {.raises: [StoreError].} =
  ## The sectors `ids` of the kind, in that order, each said as its kind describes it.
  var described = initTable[int64, Described]()
  for d in k.describe(st, ids):
    described[d.id] = d
  for id in ids:
    let texts = described.must(id).cells.mapIt(it.plainText)
    result.add Pick(id: id, name: texts[0], facts: texts[1 ..^ 1].join(", "))

proc pickSectors*(st: Session, k: SectorKind): seq[Pick] {.raises: [StoreError].} =
  ## The sectors of the kind in the user's selection, in its order.
  sectorPicks(st, k, chosenOf(st, k))

proc liveOf(st: Session, k: SectorKind): seq[int64] {.raises: [StoreError].} =
  ## The sectors of the kind (but the retired), in the kind's own order (`kinds.naturalSql`).
  st.db.query(
    int64,
    sqlOf("select s.id from ") & k.source &
      sqlOf(" where s.retired = 0 order by " & k.natural.naturalSql),
  )

proc allSectors*(st: Session, k: SectorKind): seq[Pick] {.raises: [StoreError].} =
  ## The sectors of the kind (but the retired), in the kind's own order, as its command lists them.
  sectorPicks(st, k, liveOf(st, k))

proc sectorTable*(st: Session, k: SectorKind): Listed {.raises: [StoreError].} =
  ## Those of `allSectors` as a table: each as its kind describes it (as in a ride's efforts), then its figure of each
  ## of the values always shown beside that (as the kind's command lists them).
  let ids = liveOf(st, k)
  let beside = besideShown(st, k, ids)
  result.grid = grid(k.headings & beside.headings)
  result.sortedBy = k.sortedBy & beside.sortedBy
  for d in k.describe(st, ids):
    result.grid.rows.add row(
      d.cells & beside.cells.must(d.id), selectedIf(d.selected), id = some(d.id)
    )

proc rankSectors*(
    st: Session, k: SectorKind, ids: seq[int64], order: Sorting
): seq[int64] {.raises: [StoreError].} =
  ## The sectors `ids` of the kind in the order.
  st.db.query(
    int64,
    sqlOf("select s.id from ") & k.source &
      sqlOf(" where s.id in (select value from json_each(:ids)) order by ").with(
        "ids", jsonList(ids)
      ) & orderSql(k, order),
  )

func sectorSubject(k: SectorKind): Subject =
  Subject(
    name: k.name,
    summary: ~"the {k.name} of the {k.name} selection (see `nch {k.name} --select`)",
    selected: proc(st: Session): seq[int64] {.raises: [StoreError].} =
      chosenOf(st, k),
    emptyHint: ~"see `nch {k.name} CRITERIA --select`",
    pick: some(
      Picking(
        selection: proc(st: Session): seq[Pick] {.raises: [StoreError].} =
          pickSectors(st, k),
        all: proc(st: Session): seq[Pick] {.raises: [StoreError].} =
          allSectors(st, k),
        table: proc(st: Session): Listed {.raises: [StoreError].} =
          sectorTable(st, k),
        sorts: Sorts(
          keys:
            func (all: seq[Value]): seq[SortKey] =
              keysOf(valuesOf(all, k.name)),
          rank: proc(
              st: Session, ids: seq[int64], order: Sorting
          ): seq[int64] {.raises: [StoreError].} =
            rankSectors(st, k, ids, order),
        ),
      )
    ),
  )

proc sectorContributions*(k: SectorKind, rodeNone: string): seq[Contribution] =
  ## What a kind offers as every kind does: itself, its sectors as a subject, the sections and the small map of its
  ## summary, its places on the map of the activities, and its selection after an import (`rodeNone`:
  ## `imported.selectNew`).
  @[
    contribute(sectorKindPoint, k),
    contribute(subjectPoint, sectorSubject(k)),
    contribute(summarySectionPoint, sectorProfileSection(k)),
    contribute(summarySectionPoint, attemptSection(k)),
    contribute(summaryInsetPoint, sectorMapInset(k)),
    contribute(mapPlacesPoint, mapPlaces(k)),
    contribute(afterImportPoint, selectNew(k, rodeNone)),
  ]

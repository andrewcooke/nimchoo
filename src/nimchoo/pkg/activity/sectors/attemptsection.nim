## The sectors of a kind's selection one by one, and a sector's attempts as a section of their summary (a climb's):
## what a kind's subject offers the summary (`subject/subjects`, `summary/sections`), the same for every kind.
## Each sector is titled as its kind describes it (`kinds.describe`); its section is the user's attempts on it, ranked
## (`activities/rankedrides`, the same places as the efforts of a ride: `summarysection.nim`), each with its speed over
## the length of the sector, so that the faster always has the greater.

import std/[options, sequtils, strutils, tables, times]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/lookup/lookup
import ../../library/ui/[quantity, units, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]
import ../activities/rankedrides
import ../ranks/[places, ranks]
import ../../view/summary/[blocks, sections]
import ./[chosen, kinds, listing, ranks, sorting]

{.push raises: [].}

func label(d: Described): string =
  ## "Farellones₃ (HC, 14.5km, +1,052m, 7.2%)": the sector's name, then the rest of its description (a pick's label is
  ## text).
  let texts = d.cells.mapIt(it.plainText)
  if texts.len < 2:
    texts.join
  else:
    texts[0] & " (" & texts[1 ..^ 1].join(", ") & ")"

proc sectorPicks(
    st: Session, k: SectorKind, ids: seq[int64]
): seq[Pick] {.raises: [StoreError].} =
  ## The sectors `ids` of the kind, in that order, each said as its kind describes it.  A sector has no time of its
  ## own, so no `start`.
  var described = initTable[int64, Described]()
  for d in k.describe(st, ids):
    described[d.id] = d
  for id in ids:
    result.add Pick(id: id, start: none(int64), label: label(described.must(id)))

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
  let values = valuesOf(st.extensions.get(valuePoint), k.name)
  let extra = k.besideOf(values.filterIt(it.shown))
  let ids = liveOf(st, k)
  let figures = figuresOf(st, k, extra, ids)
  result.grid = grid(k.headings & extra.mapIt(it.name))
  result.sortedBy = k.sortedBy & extra.mapIt((it.name, it.name))
  for d in k.describe(st, ids):
    var cells = d.cells
    for n, v in extra:
      cells.add figureCell(
        v,
        if d.id in figures[n]:
          some(figures[n].must(d.id))
        else:
          none(float),
      )
    result.grid.rows.add row(cells, selectedIf(d.selected), id = some(d.id))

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

proc readAttempts(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  ## The user's attempts on the sector `id`, the fastest first: the headline (how many, and their medals), then a row
  ## each.  None: the user has not ridden it.
  let length =
    st.db.scalar(float, "select length_m from sector where id = :id", id = id)
  func shown(elapsed: float): Line =
    timeOver(length, elapsed)

  rankedSection(st, effortTimes, id, "efforts", shown)

func attemptSection*(k: SectorKind): SummarySection =
  ## The attempts on a sector of the kind, offered to the summary of the kind's subject (named as the kind is).
  SummarySection(
    subject: k.name,
    name: "efforts",
    tables: @["activity", "activity_selection", "file", "tagged", "effort", "sector"],
    summary: ~"your efforts on the {k.one}, the fastest first, with their places and medals (those of the selected rides in colour)",
    read: readAttempts,
  )

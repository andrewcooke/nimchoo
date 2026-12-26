## The efforts of a ride, as a section of the summary of an activity (`summary/sections`): every pass over a sector that
## is not retired, a table for each kind (`sectors/kinds`: the climbs ...), each row the sector as its kind describes it,
## its name first (which opens it in the window; the selected in the selection's colour), then the time, with the speed over its length, and its places
## among the rider's efforts on the sector (`ranks`, which says the periods); a
## place among the first three carries its medal.  In the window the kind's headings that sort (`SectorKind.sortedBy`)
## sort the table (its own order is one of them: a climb's gain).  The headline says how many, and the medals.  Each row
## says when it was ridden, which the window shows on the profile of the ride (`blocks.Piece.about`).

import std/[options, sequtils, strutils, tables, times]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/lookup/lookup
import ../../library/ui/[laidout, quantity, units, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../ranks/[places, ranks]
import ../../view/summary/[blocks, sections]
import ./[kinds, ranks]

{.push raises: [].}

const placeHeadings = @["time"] & Period.mapIt($it)
  ## the headings of the cells after the kind's: the time, then the places (`Period`, in its order)

type Table = object ## the efforts on the sectors of one kind
  kind: string ## its name, the subject of its sectors ("climbs")
  one: string ## one of its sectors ("climb")
  headings: seq[string]
  sortedBy: seq[tuple[heading, key: string]]
  rows: seq[tuple[sector: Described, lengthM: float, standing: Standing[int64]]]
    ## in the kind's own order

func sorts(t: Table): seq[ColumnSort] =
  ## The headings that sort the table: the kind's, by their keys (not the time, nor the places: they compare efforts
  ## on different sectors).
  for (heading, key) in t.sortedBy:
    let column = t.headings.find(heading)
    doAssert column >= 0, "a heading that sorts is the kind's"
    result.add ColumnSort(heading: SortColumn(column: column, key: some(key)))

func pieces(tables: seq[Table]): seq[Piece] =
  ## The headline (how many, of each kind if there are two), then each table, its rows the sectors, named in its first
  ## column.
  let standings = tables.mapIt(it.rows.mapIt(it.standing)).concat
  let (n, won) = (plain(count(standings.len)), medals(standings))
  let kinds = tables.mapIt(counted(it.rows.len, it.one, it.kind)).join(", ")
  result = @[
    if tables.len > 1:
      headline("efforts", n, note(plain(kinds)), won)
    else:
      headline("efforts", n, note(won))
  ]
  for t in tables:
    var g = grid(t.headings & placeHeadings)
    for (d, length, s) in t.rows:
      g.rows.add row(
        d.cells & @[timeOver(length, s.figure)] & s.places.mapIt(placeCell(it)),
        selectedIf(d.selected),
        id = some(d.id),
      )
    let ridden =
      t.rows.mapIt(some(stretch(it.standing.at, it.standing.at + it.standing.figure)))
    result.add piece(g, some(Things(subject: t.kind, column: 0)), t.sorts, ridden)

proc tablesOf(
    st: Session, ext: Extensions, id: int64
): seq[Table] {.raises: [StoreError].} =
  ## The efforts of the ride, a table for each kind with any (none: no efforts).
  let standings = standings(st, effortTimes, ActivityId(id), getTime())
  if standings.len == 0:
    return @[]
  let lengths = st.db.query(
    (int64, float),
    "select id, length_m from sector where retired = 0 and id in (select value from json_each(:ids))",
    ids = jsonList(standings.mapIt(it.group)),
  ).toTable
  var tables: seq[Table]
  for kind in ext.get(sectorKindPoint):
    var t = Table(
      kind: kind.name, one: kind.one, headings: kind.headings, sortedBy: kind.sortedBy
    )
    for d in kind.describe(st, lengths.keys.toSeq):
      for s in standings:
        if s.group == d.id:
          t.rows.add (d, lengths.must(d.id), s)
    if t.rows.len > 0:
      result.add t

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  let tables = tablesOf(st, ext, id)
  if tables.len == 0:
    return @[]
  pieces(tables)

proc contribution*(): Contribution =
  ## The efforts of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "efforts",
      tables: @["activity", "file", "tagged", "effort", "sector"],
      summary:
        ~"the ride's efforts on climbs and segments, with their places and medals",
      read: read,
    ),
  )

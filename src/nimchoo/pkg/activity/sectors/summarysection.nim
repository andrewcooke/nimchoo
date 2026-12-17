## The efforts of a ride, as a section of the summary of an activity (`summary/sections`): every pass over a sector that
## is not retired, a table for each kind (`sectors/kinds`: the climbs ...), each row the sector as its kind describes it
## (in its own order; the selected in the selection's colour; its name opens it in the window), then the time and its places among the rider's efforts on the sector (`ranks`, which says
## the periods); a place among the first three carries its medal.  In the window the kind's headings that sort
## (`SectorKind.sortedBy`) and the time sort the table.  The headline says how many, and
## the medals.

import std/[algorithm, options, sequtils, sets, times]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/ui/[interval, vocabulary, window]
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
  headings: seq[string]
  sortedBy: seq[tuple[heading, key: string]]
  rows: seq[(Described, Standing[int64])]

func sorts(t: Table): seq[ColumnSort] =
  ## The headings that sort the table: the kind's, by their keys, then the time, the fastest first.
  for (heading, key) in t.sortedBy:
    let column = t.headings.find(heading)
    doAssert column >= 0, "a heading that sorts is the kind's"
    result.add ColumnSort(heading: SortColumn(column: column, key: some(key)))
  let fastest = toSeq(0 ..< t.rows.len).sortedByIt(t.rows[it][1].figure)
  result.add ColumnSort(
    heading: SortColumn(column: t.headings.len, key: none(string)),
    better: fastest,
    worse: fastest.reversed,
  )

func pieces(tables: seq[Table]): seq[Piece] =
  ## The headline, then each table, its rows the sectors, named in its first column.
  var lines = @[headline("efforts", tables.mapIt(it.rows.mapIt(it[1])).concat)]
  for t in tables:
    lines.add headingsLine(t.headings & placeHeadings)
    for (d, s) in t.rows:
      lines.add rowLine(
        d.cells.mapIt(plain(it)) & @[plain(exactInterval(s.figure))] &
          s.places.mapIt(placeCell(it)),
        selectedIf(d.selected),
      )
  blockOf(lines)
    .withThings(
      tables.mapIt(
        some(Things(subject: it.kind, column: 0, ids: it.rows.mapIt(it[0].id)))
      )
    )
    .withSorts(tables.mapIt(it.sorts))

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  let standings = standings(st, effortTimes, ActivityId(id), getTime())
  if standings.len == 0:
    return @[]
  let shown = st.db.query(
    int64,
    "select id from sector where retired = 0 and id in (select value from json_each(:ids))",
    ids = jsonList(standings.mapIt(it.group)),
  ).toHashSet
  var tables: seq[Table]
  for kind in ext.get(sectorKindPoint):
    var t = Table(kind: kind.name, headings: kind.headings, sortedBy: kind.sortedBy)
    for d in kind.describe(st, shown.toSeq):
      for s in standings:
        if s.group == d.id:
          t.rows.add (d, s)
    if t.rows.len > 0:
      tables.add t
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
      summary:
        ~"the ride's efforts on climbs and segments, with their places and medals",
      read: read,
    ),
  )

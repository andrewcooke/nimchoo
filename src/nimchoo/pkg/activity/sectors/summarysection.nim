## The efforts of a ride, as a section of the summary of an activity (`summary/sections`): every pass over a sector that
## is not retired, a table for each kind (`sectors/kinds`: the climbs ...), each row the sector as its kind describes it,
## its name after its number (as the profile of the ride marks it: `altitude/marks`, a superscript for a kind marked
## above, a subscript below; in the name's cell so that it stays when the window scrolls sideways, as the name does) (in its own order, which numbers it; the selected in the selection's colour; its name opens it in the
## window), then the time and its places among the rider's efforts on the sector (`ranks`, which says the periods); a
## place among the first three carries its medal.  In the window the kind's headings that sort (`SectorKind.sortedBy`)
## sort the table (its own order is one of them: a climb's gain), each row keeping its number.  The headline says how
## many, and the medals.  The same rows, numbered alike, are the marks on the profile (`profileMarks`): each pass over
## the sector, from its start to its finish.

import std/[options, sequtils, sets, strutils, times, unicode]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/ui/[interval, laidout, units, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../altitude/marks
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
  marks: MarkSide
    ## where its efforts are marked on the profile, which says how its rows are numbered
  rows: seq[(Described, Standing[int64])]
    ## in the kind's own order: the first is number 1

func sorts(t: Table): seq[ColumnSort] =
  ## The headings that sort the table: the kind's, by their keys (not the time, nor the places: they compare efforts
  ## on different sectors).
  for (heading, key) in t.sortedBy:
    let column = t.headings.find(heading)
    doAssert column >= 0, "a heading that sorts is the kind's"
    result.add ColumnSort(heading: SortColumn(column: column, key: some(key)))

func numbered(t: Table, k: int, name: Line): Line =
  ## The name of the row `k` after its number, the numbers padded alike so that the names line up.
  let number = markNumber(t.marks, k + 1)
  let widest = markNumber(t.marks, t.rows.len).runeLen
  plain(number & " ".repeat(widest - number.runeLen + 1)) & name

func pieces(tables: seq[Table]): seq[Piece] =
  ## The headline (how many, of each kind if there are two), then each table, its rows the sectors, named in its first
  ## column.
  let parts =
    if tables.len > 1:
      tables.mapIt(counted(it.rows.len, it.one, it.kind))
    else:
      @[]
  let t = tally(tables.mapIt(it.rows.mapIt(it[1])).concat, parts)
  result = @[headline("efforts", t.figure, t.details)]
  for t in tables:
    var g = grid(t.headings & placeHeadings)
    for k, (d, s) in t.rows:
      g.rows.add row(
        @[t.numbered(k, d.cells[0])] & d.cells[1 ..^ 1] &
          @[lineOf(exactInterval(s.figure))] & s.places.mapIt(placeCell(it)),
        selectedIf(d.selected),
        id = some(d.id),
      )
    result.add piece(g, some(Things(subject: t.kind, column: 0)), t.sorts)

proc tablesOf(
    st: Session, ext: Extensions, id: int64
): seq[Table] {.raises: [StoreError].} =
  ## The efforts of the ride, a table for each kind with any (none: no efforts).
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
    var t = Table(
      kind: kind.name,
      one: kind.one,
      headings: kind.headings,
      sortedBy: kind.sortedBy,
      marks: kind.marks,
    )
    for d in kind.describe(st, shown.toSeq):
      for s in standings:
        if s.group == d.id:
          t.rows.add (d, s)
    if t.rows.len > 0:
      result.add t

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  let tables = tablesOf(st, ext, id)
  if tables.len == 0:
    return @[]
  pieces(tables)

proc readMarks(
    st: Session, ext: Extensions, id: ActivityId
): seq[Mark] {.nimcall, raises: [StoreError].} =
  ## Each pass over a sector of the efforts' tables, numbered as its row.
  for t in tablesOf(st, ext, int64(id)):
    for k, (d, _) in t.rows:
      for (start, finish) in st.db.query(
        (float, float),
        "select start_epoch, finish_epoch from effort where activity_id = :id and sector_id = :sector",
        id = id,
        sector = d.id,
      ):
        result.add Mark(
          side: t.marks, startEpoch: start, finishEpoch: finish, number: k + 1
        )

proc profileMarks*(): Contribution =
  ## The efforts of a ride, marked on its profile.
  contribute(profileMarkPoint, ProfileMarks(name: "efforts", read: readMarks))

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

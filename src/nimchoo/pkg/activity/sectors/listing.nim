## What the command of a kind of sector lists (`nch climbs`): the sectors with the rides over each, a row a sector.  The
## places compare the best attempt of the selected rides with the user's own attempts on the sector, in each period
## ("3/12", `ranks.periodsOf`), worked out when they are wanted, from the efforts; nothing is stored.  Each sector is
## described as its kind says (`kinds.describe`).  Whatever the sectors, all their attempts count, those of the selected
## rides and the others.  (Each attempt, with its places, is in the summary of the kind: `attemptsection.nim`.)

import std/[options, sequtils, tables, times]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/lookup/lookup
import ../../library/time/time
import ../../library/ui/[interval, style, units, vocabulary]
import ../../resource/db/[sqltext, statement, store]
import ../../spine/importer/describe
import ../../spine/user/session
import ../../registry/subject/values
import ../ranks/[places, ranks]
import ./[kinds, ranks]

{.push raises: [].}

type Summary* = object
  cells*: seq[Line] ## the sector as its kind describes it (`kinds.describe`)
  manual*: bool ## its name was given by a person
  selected*: bool ## in the user's selection of its kind
  attempts*: seq[Attempt] ## the user's, oldest first
  figures*: seq[Option[float]]
    ## the figures of the values listed beside the description (`summaryLines`' `extra`), in their order

proc countRetired*(st: Store, k: SectorKind): int {.raises: [StoreError].} =
  ## How many sectors of the kind are retired (hidden).
  st.db.scalar(
    int, sqlOf("select count(*) from ") & k.source & sqlOf(" where s.retired = 1")
  )

proc countLive*(st: Store, k: SectorKind): int {.raises: [StoreError].} =
  ## How many sectors of the kind are not retired (those a list is chosen from).
  st.db.scalar(
    int, sqlOf("select count(*) from ") & k.source & sqlOf(" where s.retired = 0")
  )

# --- the rows

proc figuresOf*(
    st: Store, k: SectorKind, values: seq[Value], ids: seq[int64]
): seq[Table[int64, float]] {.raises: [StoreError].} =
  ## For each value, its figure of each of the sectors `ids` that has one.
  for v in values:
    var byId: Table[int64, float]
    for (id, x) in st.db.query(
      tuple[id: int64, x: Option[float]],
      sqlOf("select s.id, (") & v.sql & sqlOf(") from ") & k.source &
        sqlOf(" where s.id in (select value from json_each(:ids))").with(
          "ids", jsonList(ids)
        ),
    ):
      if x.isSome:
        byId[id] = x.get
    result.add byId

func besideOf*(k: SectorKind, values: seq[Value]): seq[Value] =
  ## Those of the values that need a column of their own beside the description of a sector of the kind, which has the
  ## others.
  values.filterIt(it.name notin k.headings)

func figureCell*(v: Value, x: Option[float]): Line =
  ## A figure of the value, as a table of sectors writes it.
  lineOf(
    if x.isSome:
      written(v.quantity, x.get)
    else:
      noAmount
  )

type Beside* = object
  ## the columns that are always beside the description of a sector (`besideOf` the values `shown`)
  headings*: seq[string]
  sortedBy*: seq[tuple[heading, key: string]] ## as `SectorKind.sortedBy`: every one
  cells*: Table[int64, seq[Line]] ## of each sector, by its id

proc besideShown*(
    st: Session, k: SectorKind, ids: seq[int64]
): Beside {.raises: [StoreError].} =
  ## The columns beside the description of the sectors `ids` of the kind, in the tables of the window.
  let values =
    k.besideOf(valuesOf(st.extensions.get(valuePoint), k.name).filterIt(it.shown))
  let figures = figuresOf(st, k, values, ids)
  result.headings = values.mapIt(it.name)
  result.sortedBy = values.mapIt((it.name, it.name))
  for id in ids:
    var cells: seq[Line]
    for n, v in values:
      cells.add figureCell(
        v,
        if id in figures[n]:
          some(figures[n].must(id))
        else:
          none(float),
      )
    result.cells[id] = cells

proc summaries*(
    st: Session, k: SectorKind, ids: seq[int64], extra: seq[Value] = @[]
): seq[Summary] {.raises: [StoreError].} =
  ## The sectors `ids` of the kind, in that order, with the user's attempts and the figures of the values `extra`.  A
  ## few queries for all of them, and one a value (not some for each).
  if ids.len == 0:
    return
  let wanted = jsonList(ids)
  var sums = initTable[int64, Summary]()
  for id in ids:
    sums[id] = Summary()
  for d in k.describe(st, ids):
    sums.mustMut(d.id).cells = d.cells
    sums.mustMut(d.id).selected = d.selected
  for (id, manual) in st.db.query(
    tuple[id: int64, manual: bool],
    "select id, manual from sector where id in (select value from json_each(:ids))",
    ids = wanted,
  ):
    sums.mustMut(id).manual = manual
  let attempts = attemptsOn(st, ids)
  let figures = figuresOf(st, k, extra, ids)
  for id in ids:
    var s = sums.must(id)
    s.attempts = attempts.getOrDefault(id)
    for f in figures:
      s.figures.add(
        if id in f:
          some(f.must(id))
        else:
          none(float)
      )
    result.add s

# --- the lines

proc dateText(startT: int64, zone: Timezone): string =
  dateTimeText(UnixTime(startT), zone)[0 .. 9]

const shownPeriods = [pdAllTime, pdTwelveMonths, pdThen, pdThenTwelveMonths]
  ## the periods of the table, in its order: from today, then from the selected best

proc whenText(a: Attempt, zone: Timezone): Line =
  ## "9m41s 2019-11-02": the time and the day of the ride.
  ~"{exactInterval(a.elapsed)} {dateText(int64(a.activity.startT), zone)}"

proc summaryLines*(
    k: SectorKind,
    rows: seq[Summary],
    zone: Timezone,
    room: Room,
    now: Time,
    extra: seq[Value] = @[],
    groups: seq[int] = @[],
): Ruled =
  ## A table of the sectors of the kind (`core/tabular.nim`), each as the kind describes it, then how the user did on
  ## it:
  ##
  ##     climb            length  gain     gradient  efforts  best selected       all                rank  12m  rank  ...
  ##     Cerro San Luis₄  0.5km   +89m·4C  17.8%           4  9m41s 2020-08-14    8m25s 2019-03-02   3/4   -    -     ...
  ##
  ## the best of the attempts on the selected rides, with its date, then for each period (`shownPeriods`: all time and
  ## the last twelve months, then up to the selected best and the twelve months before it) the best attempt with its
  ## date and where the selected best ranks there (`periodsOf`, with its medal).  A sector in the selection of its kind
  ## is a row in the selection's colour, as everywhere (the rides' columns say they are the selected rides' by their
  ## headings).  The values `extra` (`besideOf`: how many efforts there are) follow the description, a column each (the
  ## rows' `figures`).  `groups` (each row's group: near copies) shades every other group, not every other row
  ## (`tabular.ruledRows`).  The table is unlined, as a result listed is.
  var header = (k.headings & extra.mapIt(it.name)).mapIt(plain(it))
  header.add plain("best selected")
  for p in shownPeriods:
    header.add @[plain($p), plain("rank")]
  header.add plain("")
  var cells: seq[seq[Line]]
  for s in rows:
    var tail: seq[Line]
    let periods = periodsOf(s.attempts, now.toUnixFloat)
    tail.add periods.chosen
      .map(
        proc(a: Attempt): Line =
          whenText(a, zone)
      )
      .get(plain(notRecorded))
    for p in shownPeriods:
      let b = periods.periods[p]
      tail.add b.best
        .map(
          proc(a: Attempt): Line =
            whenText(a, zone)
        )
        .get(plain(notRecorded))
      tail.add placeCell(b.place)
    var figures: seq[Line]
    for k, v in extra:
      figures.add figureCell(v, s.figures[k])
    cells.add s.cells & figures & tail &
      @[plain(if s.manual: "manual" else: "")] # (a name given by a person)

  var table = grid(header)
  for k, cs in cells:
    table.rows.add row(
      cs,
      selectedIf(rows[k].selected),
      same = k > 0 and groups.len > 0 and groups[k] == groups[k - 1],
    )
  ruledRows(table, room)

proc totalsText*(
    st: Store, k: SectorKind, values: seq[Value], ids: seq[int64]
): Line {.raises: [StoreError].} =
  ## "; efforts 1,234": the total of each value that has one (`totalText`), over the sectors `ids`, for the last line.
  var totals: seq[Line]
  for v in values:
    let how =
      case v.total
      of toSum: "sum"
      of toMax: "max"
      of toNone: ""
    if how.len == 0 or ids.len == 0:
      continue
    let (x, covered, rows) = st.db.scalar(
      (Option[float], int, int),
      sqlOf("select " & how & "((") & v.sql & sqlOf(")), count((") & v.sql &
        sqlOf(")), count(*) from ") & k.source &
        sqlOf(" where s.id in (select value from json_each(:ids))").with(
          "ids", jsonList(ids)
        ),
    )
    if x.isSome:
      totals.add totalText(v, x.get, covered, rows)
  totalsTail(totals)

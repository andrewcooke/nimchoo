## What the command of a kind of sector lists (`nch climbs`): the sectors with the rides over each, a row a sector.  The
## places compare the best attempt of the selected rides with the user's own attempts on the sector, in each period
## ("3/12", `ranks.periodsOf`), worked out when they are wanted, from the efforts; nothing is stored.  Each sector is
## described as its kind says (`kinds.describe`).  Whatever the sectors, all their attempts count, those of the selected
## rides and the others.  (Each attempt, with its places, is in the summary of the kind: `attemptsection.nim`.)

import std/[options, sequtils, tables, times]
import ../../../core/[errors, line, tabular]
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
  cells*: seq[string] ## the sector as its kind describes it (`kinds.describe`)
  manual*: bool ## its name was given by a person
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
  for (id, manual) in st.db.query(
    tuple[id: int64, manual: bool],
    "select id, manual from sector where id in (select value from json_each(:ids))",
    ids = wanted,
  ):
    sums.mustMut(id).manual = manual
  let attempts = attemptsOn(st, ids)
  var figures: seq[Table[int64, float]]
  for v in extra:
    var byId: Table[int64, float]
    for (id, x) in st.db.query(
      tuple[id: int64, x: Option[float]],
      sqlOf("select s.id, (") & v.sql & sqlOf(") from ") & k.source &
        sqlOf(" where s.id in (select value from json_each(:ids))").with("ids", wanted),
    ):
      if x.isSome:
        byId[id] = x.get
    figures.add byId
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

proc whenText(a: Attempt, zone: Timezone): string =
  ## "9m41s 2019-11-02": the time and the day of the ride.
  exactInterval(a.elapsed) & " " & dateText(int64(a.activity.startT), zone)

proc summaryLines*(
    k: SectorKind,
    rows: seq[Summary],
    zone: Timezone,
    room: Room,
    now: Time,
    extra: seq[Value] = @[],
    groups: seq[int] = @[],
): seq[RuledLine] =
  ## A table of the sectors of the kind (`core/tabular.nim`), each as the kind describes it, then how the user did on it:
  ##
  ##     climb            cat  length  gain  gradient  best selected       all                rank  12m  rank  ...  attempts
  ##     Cerro San Luis₄  4    0.5km   +89m  17.8%     9m41s 2020-08-14    8m25s 2019-03-02   3/4   -    -     ...         4
  ##
  ## the best of the attempts on the selected rides, with its date (in the selection's colour), then for each period
  ## (`shownPeriods`: all time and the last twelve months, then up to the selected best and the twelve months before it)
  ## the best attempt with its date and where the selected best ranks there (`periodsOf`; in the selection's colour, with
  ## its medal), then how many attempts there are.  The values `extra` (those used that the description lacks: the
  ## efforts) follow the description, a column each (the rows' `figures`).  `groups` (each row's group: near copies)
  ## shades every other group, not every other row (`tabular.ruledRows`).  The table is unlined, as a result listed is.
  let selected = proc(l: Line): Line =
    l.within(selectedStyle)
  var header = (k.headings & extra.mapIt(it.name)).mapIt(plain(it))
  header.add selected(plain("best selected"))
  for p in shownPeriods:
    header.add @[plain($p), selected(plain("rank"))]
  header.add @[plain("attempts"), plain("")]
  var cells: seq[seq[Line]]
  for s in rows:
    var tail: seq[Line]
    let periods = periodsOf(s.attempts, now.toUnixFloat)
    tail.add selected(
      plain(
        periods.chosen
          .map(
            proc(a: Attempt): string =
              whenText(a, zone)
          )
          .get(notRecorded)
      )
    )
    for p in shownPeriods:
      let b = periods.periods[p]
      tail.add plain(
        b.best
          .map(
            proc(a: Attempt): string =
              whenText(a, zone)
          )
          .get(notRecorded)
      )
      tail.add selected(placeCell(b.place))
    tail.add plain($s.attempts.len)
    var figures: seq[Line]
    for k, v in extra:
      figures.add plain(
        s.figures[k]
          .map(
            proc(x: float): string =
              written(v.quantity, x)
          )
          .get(notRecorded)
      )
    cells.add s.cells.mapIt(plain(it)) & figures & tail &
      @[plain(if s.manual: "manual" else: "")] # (a name given by a person)

  var lines: seq[Line]
  lines.add headingsLine(header)
  for k, row in cells:
    lines.add rowLine(
      row,
      if k > 0 and groups.len > 0 and groups[k] == groups[k - 1]:
        @[anyStyle(sameStyle)]
      else:
        @[],
    )
  ruledRows(lines, room)

proc totalsText*(
    st: Store, k: SectorKind, values: seq[Value], ids: seq[int64]
): string {.raises: [StoreError].} =
  ## "; efforts 1,234": the total of each value that has one (`totalText`), over the sectors `ids`, for the last line.
  var totals: seq[string]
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

## What `nch climbs` shows of the rides over each climb: a summary line a climb, and with -v the attempts under it.
## There are two kinds of rank, and they are never shown together.  The personal places compare the best attempt of the
## selected rides with the user's own attempts on the climb, in each period ("3/12", `segments/ranks.periodsOf`; with -v
## each attempt's rank among all of them); the leaderboard rank compares each person's best time ("4 of 6", with
## `--everyone`).  Both are worked out when they are wanted, from the efforts; nothing is stored.
##
## Which climbs are shown is not decided here: the selected rides' climbs, or those whose name holds some text.
## Whatever the climbs, all their attempts count, those of the selected rides and the others.

import std/[algorithm, options, sequtils, tables, times]
import ../../../core/[errors, line, tabular]
import ../../library/lookup/lookup
import ../../library/time/time
import ../../library/ui/[interval, style, units, vocabulary]
import ../../resource/db/[sqltext, statement, store]
import ../../spine/importer/describe
import ../../spine/user/session
import ../../registry/subject/values
import ../ranks/[places, ranks]
import ../segments/[display, ranks, shown]
import ./[describe, report]

{.push raises: [].}

type Summary* = object
  climb*: ClimbInfo
  manual*: bool ## its name was given by a person
  attempts*: seq[Attempt] ## the user's, oldest first
  riders*: seq[Rider] ## each person's best, the fastest first
  figures*: seq[Option[float]]
    ## the figures of the values listed beside the description (`summaryLines`' `extra`), in their order

# --- which climbs

proc climbsOfActivities*(
    st: Store, activities: seq[ActivityId]
): seq[int64] {.raises: [StoreError].} =
  ## The climbs (not retired) that the activities went up, the biggest first.  (The list is bound as one value, see `jsonList`.)
  if activities.len == 0:
    return
  st.db.query(
    int64,
    "select s.id from segment s join climb c on c.segment_id = s.id where s.retired = 0 and exists (select 1 from effort e " &
      "where e.segment_id = s.id and e.activity_id in (select value from json_each(:ids))) " &
      "order by c.gain_m desc, s.id",
    ids = jsonList(activities),
  )

proc namedClimbs*(
    st: Store, texts: seq[string], retired = false
): seq[int64] {.raises: [StoreError].} =
  ## The climbs whose name as shown ("Farellones₂") holds any of the texts, case and accents ignored, the biggest first:
  ## those not retired, or (`retired`) those retired.  "farellones 2" and "farellones2" mean "farellones₂" as well
  ## (`ordinalForms`).  A text that no climb has is an error, as in `activities --climbs`.
  var found: seq[int64]
  for (t, hits) in climbsNamed(st, texts, retiredToo = retired):
    if hits.len == 0:
      raiseStore(noClimbNamed(t, retiredToo = retired))
    found.add hits
  for id in st.db.query(
    int64,
    "select s.id from segment s join climb c on c.segment_id = s.id where s.retired = :retired order by c.gain_m desc, s.id",
    retired = ord(retired),
  ):
    if id in found:
      result.add id

# --- the rows

type ClimbRow =
  tuple[
    id: int64, lengthM, gainM, gradient: float, category: Option[string], manual: bool
  ]

proc summaries*(
    st: Session, ids: seq[int64], extra: seq[Value] = @[]
): seq[Summary] {.raises: [StoreError].} =
  ## The climbs `ids`, in that order, with the user's attempts, everyone's best times and the figures of the values
  ## `extra`.  Three queries for all of them, and one a value (not three for each): the ranks are the database's
  ## (`rank()`: equal times share a rank, the next is one plus the number of faster times).
  if ids.len == 0:
    return
  let names = shownNames(st)
  let wanted = jsonList(ids)
  var sums = initTable[int64, Summary]()
  for id in ids:
    sums[id] = Summary()
  for r in st.db.query(
    ClimbRow,
    "select s.id, s.length_m, c.gain_m, c.gradient_pct, c.category, s.manual from segment s join climb c on c.segment_id = s.id " &
      "where s.id in (select value from json_each(:ids))",
    ids = wanted,
  ):
    sums.mustMut(r.id).climb = climbOf(
      names.getOrDefault(r.id, notYetNamed), r.category, r.lengthM, r.gainM, r.gradient
    )
    sums.mustMut(r.id).manual = r.manual
  let attempts = attemptsOn(st, ids)
  let riders = ridersOn(st, ids)
  var figures: seq[Table[int64, float]]
  for v in extra:
    var byId: Table[int64, float]
    for (id, x) in st.db.query(
      tuple[id: int64, x: Option[float]],
      sqlOf("select s.id, (") & v.sql &
        sqlOf(
          ") from segment s join climb c on c.segment_id = s.id where s.id in (select value from json_each(:ids))"
        )
        .with("ids", wanted),
    ):
      if x.isSome:
        byId[id] = x.get
    figures.add byId
  for id in ids:
    var s = sums.must(id)
    s.attempts = attempts.getOrDefault(id)
    s.riders = riders.getOrDefault(id)
    for f in figures:
      s.figures.add(
        if id in f:
          some(f.must(id))
        else:
          none(float)
      )
    result.add s

# --- the lines

func rankText(rank, total: int): string =
  $rank & " of " & $total

proc dateText(startT: int64, zone: Timezone): string =
  dateTimeText(UnixTime(startT), zone)[0 .. 9]

const shownPeriods = [pdAllTime, pdTwelveMonths, pdThen, pdThenTwelveMonths]
  ## the periods of the table, in its order: from today, then from the selected best

proc whenText(a: Attempt, zone: Timezone): string =
  ## "9m41s 2019-11-02": the time and the day of the ride.
  exactInterval(a.elapsed) & " " & dateText(int64(a.activity.startT), zone)

proc summaryLines*(
    rows: seq[Summary],
    everyone, verbose: bool,
    zone: Timezone,
    room: Room,
    now: Time,
    extra: seq[Value] = @[],
    groups: seq[int] = @[],
): tuple[lines: seq[Line], attempts: seq[bool]] =
  ## A table of the climbs (`core/tabular.nim`), each the standard way, then how the user did on it:
  ##
  ##     climb            cat  length  gain  gradient  best selected       all                rank  12m  rank  ...  attempts
  ##     Cerro San Luis₄  4    0.5km   +89m  17.8%     9m41s 2020-08-14    8m25s 2019-03-02   3/4   -    -     ...         4
  ##
  ## the best of the attempts on the selected rides, with its date (in the selection's colour), then for each period
  ## (`shownPeriods`: all time and the last twelve months, then up to the selected best and the twelve months before it)
  ## the best attempt with its date and where the selected best ranks there (`periodsOf`; in the selection's colour, with
  ## its medal), then how many attempts there are.  Or, with `everyone`, the people: how many have ridden it, the fastest
  ## and who, and where the user's best is among them.  With `verbose` the attempts (or the people's best times) follow
  ## each climb, the fastest first; those of the selected rides in the selection's colour.  The values `extra` (those
  ## used that the description lacks: the efforts) follow the description, a column each (the rows' `figures`).
  ## `groups` (each row's group: near copies) shades every other group, not every other row (`tabular.ruledRows`).  The
  ## table is unlined, as a result listed is; with each line, whether it is an attempt (not a row of the climbs' table).
  let selected = proc(l: Line): Line =
    l.within(selectedStyle)
  var header = (climbHeadings & extra.mapIt(it.name)).mapIt(plain(it))
  if everyone:
    header.add @["riders", "fastest", "by", "you", ""].mapIt(plain(it))
  else:
    header.add selected(plain("best selected"))
    for p in shownPeriods:
      header.add @[plain($p), selected(plain("rank"))]
    header.add @[plain("attempts"), plain("")]
  var cells: seq[seq[Line]]
  for s in rows:
    var tail: seq[Line]
    if everyone:
      if s.riders.len == 0:
        tail = @["0", notRecorded, notRecorded, notRecorded].mapIt(plain(it))
      else:
        var you = notRecorded
        for r in s.riders:
          if r.me:
            you = rankText(r.rank, r.total)
        tail = @[
          $s.riders.len, exactInterval(s.riders[0].elapsed), s.riders[0].user, you
        ].mapIt(plain(it))
    else:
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
    cells.add climbCells(s.climb).mapIt(plain(it)) & figures & tail &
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
  let table = ruledRows(lines, room)
  for k, l in table:
    result.lines.add l.line
    result.attempts.add false
    let last = k == table.high or table[k + 1].row != l.row
    if not verbose or l.row < 0 or not last:
      continue
    let s = rows[l.row]
    var inner: seq[Line]
    if everyone:
      for r in s.riders:
        inner.add rowLine(
          @[
            $r.rank,
            exactInterval(r.elapsed),
            r.user & (if r.me: " (you)" else: ""),
            dateText(r.startT, zone),
          ].mapIt(plain(it))
        )
    else:
      var sorted = s.attempts
      sorted.sort(
        proc(a, b: Attempt): int =
          cmp(a.elapsed, b.elapsed)
      )
      for a in sorted:
        inner.add rowLine(
          @[$a.rank, exactInterval(a.elapsed), activityLine(a.activity, zone)].mapIt(
            plain(it)
          ),
          selectedIf(a.selected),
        )
    if inner.len == 0:
      continue
    # (no headings: the climb's row says what they are)
    for e in ruled(inner, room, indent = 4):
      result.lines.add e
      result.attempts.add true

## What `nch climbs` shows of the rides over each climb: a summary line a climb, and with -v the attempts under it.
## There are two ranks, and they are never shown together.  The personal rank compares one attempt with the user's own
## attempts on the climb ("3 of 12"); the leaderboard rank compares each person's best time ("4 of 6", with `--everyone`).
## Both are worked out when they are wanted, from the efforts; nothing is stored.
##
## Which climbs are shown is not decided here: the selected rides' climbs, or those whose name holds some text.
## Whatever the climbs, all their attempts count, those of the selected rides and the others.

import std/[algorithm, options, sequtils, tables, times]
import ../../core/ruled
import ../db/[sqltext, statement]
import ../selection/selection
import ../db/store
import ../../core/errors
import ../fit/time
import ../importer/active
import ../tags/sport
import ../importer/describe
import ../util/lookup/lookup
import ../ui/style
import ../../core/markup
import ../ui/units
import ../ui/vocabulary
import ./[describe, display, report]
import ../user/session

{.push raises: [].}

type
  Attempt* = object ## One pass of the user over a climb.
    activityId*: ActivityId
    activity*: ActivityInfo
    elapsed*: float ## seconds, gate to gate
    rank*, total*: int ## the personal rank: 1 for the fastest of the user's own attempts
    selected*: bool ## the ride is one of the selected activities

  Rider* = object ## A person's best time on a climb.
    user*: string
    elapsed*: float
    startT*: int64 ## when the ride began (Unix seconds)
    rank*, total*: int ## the leaderboard rank: 1 for the fastest person
    me*: bool

  Summary* = object
    climb*: ClimbInfo
    manual*: bool ## its name was given by a person
    attempts*: seq[Attempt] ## the user's, oldest first
    riders*: seq[Rider] ## each person's best, the fastest first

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

proc namedClimbs*(st: Store, texts: seq[string]): seq[int64] {.raises: [StoreError].} =
  ## The climbs (not retired) whose name as shown ("Farellones₂") holds any of the texts, case and accents ignored, the
  ## biggest first.  "farellones 2" and "farellones2" mean "farellones₂" as well (`ordinalForms`).  A whole number that
  ## no name holds is a climb's number (`climbNumber`).  A text that no climb has is an error, as in `activities --climbs`.
  var found: seq[int64]
  for (t, hits) in climbsNamed(st, texts, retiredToo = false):
    if hits.len == 0:
      raiseStore(noClimbNamed(t, retiredToo = false))
    found.add hits
  for id in st.db.query(
    int64,
    "select s.id from segment s join climb c on c.segment_id = s.id where s.retired = 0 order by c.gain_m desc, s.id",
  ):
    if id in found:
      result.add id

# --- the rows

type
  ClimbRow =
    tuple[
      id: int64, lengthM, gainM, gradient: float, category: Option[string], manual: bool
    ]
  AttemptRow =
    tuple[
      segmentId, activityId, startT: int64,
      sport: string,
      distanceM: Option[float],
      activeS: float,
      place, name: Option[string],
      elapsed: float,
      selected: bool,
      rank, total: int,
    ]
  BestRow =
    tuple[
      segmentId, userId: int64,
      user: string,
      elapsed: float,
      startT: int64,
      rank, total: int,
    ]

proc summaries*(st: Session, ids: seq[int64]): seq[Summary] {.raises: [StoreError].} =
  ## The climbs `ids`, in that order, with the user's attempts and everyone's best times.  Three queries for all of them
  ## (not three for each): the ranks are the database's (`rank()`: equal times share a rank, the next is one plus the
  ## number of faster times).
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
      names.getOrDefault(r.id, unnamed), r.category, r.lengthM, r.gainM, r.gradient
    )
    sums.mustMut(r.id).manual = r.manual
  for r in st.db.query(
    AttemptRow,
    sqlOf(
      "select e.segment_id, a.id, a.start_epoch, " & sportSql() & ", a.distance_m, " &
        activeSql() & """,
              nullif(a.start_place, ''), nullif(a.name, ''), e.elapsed_s,
              a.id in """
    ) & selectedSql(st.userId) &
      sqlOf(
        """,
              rank() over (partition by e.segment_id order by e.elapsed_s),
              count(*) over (partition by e.segment_id)
         from effort e join activity a on a.id = e.activity_id join file f on f.id = a.file_id
        where e.segment_id in (select value from json_each(:ids)) and f.user_id = :userId
        order by e.segment_id, a.start_epoch, e.start_epoch"""
      )
      .with("userId", st.userId)
      .with("ids", wanted),
  ):
    let (sport, subSport) = sportParts(r.sport)
    let info = ActivityInfo(
      startT: UnixTime(r.startT),
      sport: sport,
      subSport: subSport,
      distanceM: r.distanceM,
      activeS: r.activeS,
      place: r.place,
      name: r.name,
    )
    sums.mustMut(r.segmentId).attempts.add Attempt(
      activityId: ActivityId(r.activityId),
      activity: info,
      elapsed: r.elapsed,
      selected: r.selected,
      rank: r.rank,
      total: r.total,
    )
  # each person's best: the fastest time, the earlier ride if two are equal; then the people ranked by it
  for r in st.db.query(
    BestRow,
    """with each as (
         select e.segment_id, f.user_id, u.name, e.elapsed_s, a.start_epoch,
                row_number() over (partition by e.segment_id, f.user_id order by e.elapsed_s, a.start_epoch) as n
           from effort e join activity a on a.id = e.activity_id join file f on f.id = a.file_id
           join user u on u.id = f.user_id
          where e.segment_id in (select value from json_each(:ids))),
       best as (select * from each where n = 1)
       select segment_id, user_id, name, elapsed_s, start_epoch,
              rank() over (partition by segment_id order by elapsed_s),
              count(*) over (partition by segment_id)
         from best order by segment_id, elapsed_s, start_epoch, user_id""",
    ids = wanted,
  ):
    sums.mustMut(r.segmentId).riders.add Rider(
      user: r.user,
      elapsed: r.elapsed,
      startT: r.startT,
      rank: r.rank,
      total: r.total,
      me: r.userId == int64(st.userId),
    )
  for id in ids:
    result.add sums.must(id)

# --- the lines

func rankText(rank, total: int): string =
  $rank & " of " & $total

proc dateText(startT: int64, zone: Timezone): string =
  dateTimeText(UnixTime(startT), zone)[0 .. 9]

func best(s: Summary, selectedOnly = false): Option[Attempt] =
  ## The user's fastest attempt (the first, if several are equal); with `selectedOnly`, the fastest of those on selected rides.
  for a in s.attempts:
    if selectedOnly and not a.selected:
      continue
    if result.isNone or a.elapsed < result.get.elapsed:
      result = some(a)

proc summaryLines*(
    rows: seq[Summary], everyone, verbose: bool, zone: Timezone, room: Room
): seq[Line] =
  ## A table of the climbs (`core/ruled.nim`), each the standard way, then how the user did on it:
  ##
  ##     climb                 cat  length   gain  gradient             best    best selected  rank  attempts
  ##     Cerro San Luis₄  4       0.5km   +89m     17.8%  8:25 2019-03-02  9:41 2020-08-14     3         4
  ##
  ## the best time of all the user's attempts, with its date, and (in the selection's colour) the best of those on the
  ## selected rides, with its date, and where that one ranks among all the user's own attempts, then how many there are.  Or, with `everyone`, the people: how many have ridden it, the fastest and who,
  ## and where the user's best is among them.  With `verbose` the attempts (or the people's best times) follow each
  ## climb, the fastest first; those of the selected rides in the selection's colour and, where `room.marked` (there is no
  ## colour), in brackets.
  let header =
    climbHeadings & (
      if everyone:
        @["riders", "fastest", "by", "you", ""]
      else:
        @["best", "best selected", "rank", "attempts", ""]
    )
  var cells: seq[seq[string]]
  for s in rows:
    var tail: seq[string]
    if everyone:
      if s.riders.len == 0:
        tail = @["0", notRecorded, notRecorded, notRecorded]
      else:
        var you = notRecorded
        for r in s.riders:
          if r.me:
            you = rankText(r.rank, r.total)
        tail = @[$s.riders.len, duration(s.riders[0].elapsed), s.riders[0].user, you]
    else:
      if s.attempts.len == 0:
        tail = @[notRecorded, notRecorded, notRecorded, "0"]
      else:
        let fastest = s.best.get
        let chosen = s.best(selectedOnly = true)
        tail = @[
          duration(fastest.elapsed) & " " &
            dateText(int64(fastest.activity.startT), zone),
          (
            if chosen.isSome:
            duration(chosen.get.elapsed) & " " &
              dateText(int64(chosen.get.activity.startT), zone)
            else: notRecorded
          ),
          (if chosen.isSome: $chosen.get.rank else: notRecorded),
          $s.attempts.len,
        ]
    cells.add climbCells(s.climb) & tail &
      @[(if s.manual: "manual" else: "")] # (a name given by a person)
  var right: set[0 .. 31] = {2, 3, 4, 5, 6}
  if not everyone:
    right = right + {7, 8}
  var selectedCols: set[0 .. 31] = {}
  if not everyone:
    selectedCols = {6, 7}
  var styled: seq[seq[Line]]
  for row in cells:
    var line: seq[Line]
    for c, cell in row:
      line.add(
        if c in selectedCols:
          ~"<{selectedStyle} {cell}>"
        else:
          plain(cell)
      )
    styled.add line
  var headings: seq[Line]
  for c, h in header:
    headings.add(
      if c in selectedCols:
        ~"<{selectedStyle} {h}>"
      else:
        plain(h)
    )
  let table = ruledRows(headings, styled, room, right = right, alternate = false)
    # (the selection's columns are a band of their own)
  for k, l in table:
    result.add l.line
    let last = k == table.high or table[k + 1].row != l.row
    if not verbose or l.row < 0 or not last:
      continue
    let s = rows[l.row]
    var inner: seq[seq[string]]
    var chosen: seq[seq[StyleName]]
      # the attempts of selected rides: in the selection's colour
    if everyone:
      for r in s.riders:
        inner.add @[
          $r.rank,
          duration(r.elapsed),
          r.user & (if r.me: " (you)" else: ""),
          dateText(r.startT, zone),
        ]
        chosen.add @[]
    else:
      var sorted = s.attempts
      sorted.sort(
        proc(a, b: Attempt): int =
          cmp(a.elapsed, b.elapsed)
      )
      for a in sorted:
        inner.add @[$a.rank, duration(a.elapsed), activityLine(a.activity, zone)]
        chosen.add(
          if a.selected:
            @[selectedStyle]
          else:
            @[]
        )
    if inner.len == 0:
      continue
    let noHeadings = newSeq[string](inner[0].len)
      # (none: the climb's row says what they are)
    for e in ruledRows(
      noHeadings,
      inner.mapIt(it.mapIt(plain(it))),
      Room(columns: room.columns - 4, marked: room.marked),
      right = {0, 1},
      rowStyles = chosen,
      alternate = false, # (the selected rides are a band of their own)
    ):
      # (where there is no colour, a selected ride in brackets, as everywhere: the bracket in the indent, so nothing
      # moves)
      result.add(
        if room.marked:
          ~"   " & bracketed(e.line, chosen[e.row].len > 0)
        else:
          ~"    " & e.line
      )

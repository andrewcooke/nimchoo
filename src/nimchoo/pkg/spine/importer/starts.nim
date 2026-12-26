## The activities that started at a time typed (`--starts TIME...`, of `nch activities` and `nch tags`): reading the
## times, and the condition in SQL.

import std/[options, strutils, times]
import ../../../core/[errors, markup]
import ../../library/args/args
import ../../library/ui/clockspans
import ../../resource/db/[sqltext, statement]
import ../user/session

{.push raises: [].}

type Clock* = enum
  ## The zone `--starts` reads times in: the computer's, as SQLite reads it (`'localtime'`, the same as
  ## `times.local()`).
  ckUtc ## the computer's zone is UTC (as the tests say)
  ckLocal

func clockOf*(zone: Timezone): Clock =
  ## How SQLite reads a time in `zone`, the computer's (`local()`) or UTC (the tests'); no other is given.
  {.cast(noSideEffect).}:
    if zone == utc():
      ckUtc
    else:
      doAssert zone == local(), "a time zone that is neither the computer's nor UTC"
      ckLocal

func readStarts*(
    name: string, values: seq[string], spans: var seq[ClockSpan]
): Problem =
  ## The times after the option `name`, added to `spans`, each once.
  for v in values:
    let t = v.strip
    if t.len == 0:
      continue
    let span = parseClockSpan(t)
    if span.isNone:
      if isMixed(t):
        return refuse(
          ~"`{name}` '{t}' has a date at one end and a time of day at the other: a range is of dates, or of times of day"
        )
      if isBackwards(t):
        return refuse(~"`{name}` '{t}' is backwards: its first date is after its last")
      return refuse(
        ~"`{name}` takes a date or a time, as 2025, 2025-11, 2025-11-03, 2025-11-03T09:30 or 14:00, or a range of them, 2025-11-01..2025-11-15 (not '{t}')"
      )
    if span.get notin spans:
      spans.add span.get
  if spans.len == 0:
    return refuse(~"`{name}` needs a date or a time, like 2025-11-03")
  fine

func clockSql(clock: Clock, own: bool): string =
  ## When the activity started, as the clock's text: on the computer's clock, or on the one of the zone it
  ## was ridden in where that is known (`own`).
  let computer =
    case clock
    of ckUtc: "datetime(a.start_epoch, 'unixepoch')"
    of ckLocal: "datetime(a.start_epoch, 'unixepoch', 'localtime')"
  if own:
    "coalesce(datetime(a.start_epoch + coalesce(a.zone_offset_s, a.file_offset_s), 'unixepoch'), " &
      computer & ")"
  else:
    computer

func ofTimeOfDay(clock: string): string =
  ## The time of day of a clock's text, in SQL (`clock` is an SQL expression).
  "substr(" & clock & ", " & $(timeOfDayAt + 1) & ")"

func startsSql*(spans: seq[ClockSpan], clock: Clock, own = false): Sql =
  ## " and ((<clock> >= :startL0 and <clock> < :startH0) or ...) and (...)": the activity started in one of the spans of
  ## dates, and in one of those of times of day.  `a` is an activity (`activity`, `activity_all`); `own`: each on the
  ## clock it was ridden by, where that is known.
  var kinds: array[SpanKind, seq[string]]
  for i, s in spans:
    let started = clockSql((if s.utc: ckUtc else: clock), own and not s.utc)
    let at =
      case s.kind
      of skDate:
        started
      of skTimeOfDay:
        ofTimeOfDay(started)
    var ends: seq[string]
    if s.lo.isSome:
      let n = "startL" & $i
      ends.add at & " >= :" & n
      result.args.add (n, arg(s.lo.get))
    if s.hi.isSome:
      let n = "startH" & $i
      ends.add at & " < :" & n
      result.args.add (n, arg(s.hi.get))
    kinds[s.kind].add "(" & ends.join(if s.passesMidnight: " or " else: " and ") & ")"
  for k in SpanKind:
    if kinds[k].len > 0:
      result.text.add " and (" & kinds[k].join(" or ") & ")"

proc startless*(
    st: Session, spans: seq[ClockSpan], clock: Clock
): int {.raises: [StoreError].} =
  ## In how many of the spans no activity of the user's started, retired or not.
  for s in spans:
    if st.db.scalar(
      int,
      sqlOf(
        "select exists (select 1 from activity_all a join file f on f.id = a.file_id where f.user_id = :owner"
      )
        .with("owner", st.userId) & startsSql(@[s], clock) & ")",
    ) == 0:
      inc result

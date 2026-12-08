## `--starts TIME...`: when an activity started, as the person writes it.  Pure: the times are read as they are written,
## on the clock of a zone that the query chooses (`wallSql`), so no zone is needed to read them.
##
## * a time written to a precision means the whole of it: `2025` the year, `2025-11` the month, `2025-11-03` the day,
##   `2025-11-03T09:30` (or `'2025-11-03 09:30'`) the minute, with `:45` the second;
## * a time of day alone (`14:00`, `06:00:30`) is that minute (second) on any day;
## * `a..b` is from the start of `a` to the end of `b`, `a..` and `..b` are open; the two ends are of one kind (dates, or
##   times of day); a range of times of day may pass midnight (`22:00..02:00`), one of dates may not go backwards;
## * the values of a kind are joined with "or", the two kinds with "and" (`--starts 2025 2026-01 06:00..09:00`: the
##   mornings of 2025 and of January 2026).
##
## Each is a span of the clock's text, from `lo` (included) to `hi` (not), as SQLite writes a time (`2025-11-03 09:30:00`;
## a time of day is its last eight characters), so that a comparison of texts is a comparison of times.

import std/[options, times]
import ../../library/ui/ranges

{.push raises: [].}

type
  StartKind* = enum
    skDate ## a date, or a date and a time: those instants
    skTimeOfDay ## a time of day, on any day

  StartSpan* = object
    ## When an activity may start: from `lo` (included) to `hi` (not), as the clock's text (none: open at that end).
    kind*: StartKind
    lo*, hi*: Option[string]

  Moment = object ## one end as written: when it starts, and when the next one would
    kind: StartKind
    first, next: string

const
  clockFormat = "yyyy-MM-dd HH:mm:ss" ## SQLite's `datetime()`
  timeOfDayAt = 11 ## where the time of day starts in the clock's text
  dateForms = [
    ("yyyy-MM-dd'T'HH:mm:ss", TimeInterval(seconds: 1)),
    ("yyyy-MM-dd HH:mm:ss", TimeInterval(seconds: 1)),
    ("yyyy-MM-dd'T'HH:mm", TimeInterval(minutes: 1)),
    ("yyyy-MM-dd HH:mm", TimeInterval(minutes: 1)),
    ("yyyy-MM-dd", TimeInterval(days: 1)),
    ("yyyy-MM", TimeInterval(months: 1)),
    ("yyyy", TimeInterval(years: 1)),
  ] ## each form, and how long what it says lasts
  timeForms =
    [("HH:mm:ss", TimeInterval(seconds: 1)), ("HH:mm", TimeInterval(minutes: 1))]
  endOfDay = "24:00:00" ## the end of the last minute of a day, as a time of day

func clockText(t: DateTime): string =
  {.cast(noSideEffect).}:
    try:
      t.format(clockFormat)
    except ValueError:
      raiseAssert "a fixed format"

func readAs(s, form: string): Option[DateTime] =
  ## `s` in exactly the form (the zone is UTC: a clock's text has no zone).
  {.cast(noSideEffect).}:
    try:
      let t = parse(s, form, utc())
      if t.format(form) == s:
        # (`parse` takes `2025-1` for `2025-01`, and a day past the month's end)
        return some(t)
    except TimeParseError, TimeFormatParseError, ValueError, OverflowDefect, IndexDefect:
      discard
  none(DateTime)

func momentOf(s: string): Option[Moment] =
  ## One end, as written; none if it is not a date, a date and time, or a time of day.
  for (form, lasts) in dateForms:
    let t = readAs(s, form)
    if t.isSome:
      {.cast(noSideEffect).}:
        return some(
          Moment(kind: skDate, first: clockText(t.get), next: clockText(t.get + lasts))
        )
  for (form, lasts) in timeForms:
    let t = readAs("2000-01-01 " & s, "yyyy-MM-dd " & form)
    if t.isSome:
      {.cast(noSideEffect).}:
        let next = t.get + lasts
        return some(
          Moment(
            kind: skTimeOfDay,
            first: clockText(t.get)[timeOfDayAt ..^ 1],
            next:
              if next.monthday == 1:
                clockText(next)[timeOfDayAt ..^ 1]
              else:
                endOfDay,
          )
        )
  none(Moment)

func parseStart*(s: string): Option[StartSpan] =
  ## A value of `--starts`: one time, or a range of them; none if it cannot be read, its ends are of different kinds, or
  ## a range of dates goes backwards.
  let e = ends(s)
  if e.isNone:
    let m = momentOf(s)
    if m.isNone:
      return none(StartSpan)
    return
      some(StartSpan(kind: m.get.kind, lo: some(m.get.first), hi: some(m.get.next)))
  let (a, b) = e.get
  if a.len == 0 and b.len == 0:
    return none(StartSpan)
  let lo =
    if a.len > 0:
      momentOf(a)
    else:
      none(Moment)
  let hi =
    if b.len > 0:
      momentOf(b)
    else:
      none(Moment)
  if (a.len > 0 and lo.isNone) or (b.len > 0 and hi.isNone):
    return none(StartSpan)
  if lo.isSome and hi.isSome:
    if lo.get.kind != hi.get.kind:
      return none(StartSpan)
    if lo.get.kind == skDate and lo.get.first >= hi.get.next:
      return none(StartSpan)
  let kind = if lo.isSome: lo.get.kind else: hi.get.kind
  some(
    StartSpan(
      kind: kind,
      lo: (if lo.isSome: some(lo.get.first) else: none(string)),
      hi: (if hi.isSome: some(hi.get.next) else: none(string)),
    )
  )

func isMixed*(s: string): bool =
  ## Whether `s` is a range whose ends can each be read, but are of different kinds (a date and a time of day).
  let e = ends(s)
  if e.isNone or e.get.lo.len == 0 or e.get.hi.len == 0:
    return false
  let (a, b) = (momentOf(e.get.lo), momentOf(e.get.hi))
  a.isSome and b.isSome and a.get.kind != b.get.kind

func isBackwardsStart*(s: string): bool =
  ## Whether `s` is a range of dates whose ends can each be read, but whose first is after its last.
  let e = ends(s)
  if e.isNone or e.get.lo.len == 0 or e.get.hi.len == 0:
    return false
  let (a, b) = (momentOf(e.get.lo), momentOf(e.get.hi))
  a.isSome and b.isSome and a.get.kind == skDate and b.get.kind == skDate and
    a.get.first >= b.get.next

func passesMidnight*(span: StartSpan): bool =
  ## Whether a span of times of day goes past midnight (`22:00..02:00`).
  span.kind == skTimeOfDay and span.lo.isSome and span.hi.isSome and
    span.lo.get >= span.hi.get

func ofTimeOfDay*(clock: string): string =
  ## The time of day of a clock's text, in SQL (`clock` is an SQL expression).
  "substr(" & clock & ", " & $(timeOfDayAt + 1) & ")"

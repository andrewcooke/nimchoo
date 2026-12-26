## A span of time as a person writes it (`nch activities --starts`, `nch plot --days`).  Pure: the times are read as
## they are written, on a clock whose zone the caller chooses, so no zone is needed to read them.
##
## * a time written to a precision means the whole of it: `2025` the year, `2025-11` the month, `2025-11-03` the day,
##   `2025-11-03T09:30` (or `'2025-11-03 09:30'`) the minute, with `:45` the second; with a `Z` after it, a date and
##   time is in UTC, whatever the clock's zone (`utc`);
## * a time of day alone (`14:00`, `06:00:30`) is that minute (second) on any day;
## * `a..b` is from the start of `a` to the end of `b`, `a..` and `..b` are open; the two ends are of one kind (dates,
##   or times of day); a range of times of day may pass midnight (`22:00..02:00`), one of dates may not go backwards;
## * `parseDays` reads only days, months and years (and ranges of them).
##
## Each is a span of the clock's text, from `lo` (included) to `hi` (not), as SQLite writes a time (`2025-11-03
## 09:30:00`; a time of day is its last eight characters), so that a comparison of texts is a comparison of times.

import std/[options, strutils, times]
import ./ranges

{.push raises: [].}

type
  SpanKind* = enum
    skDate ## a date, or a date and a time: those instants
    skTimeOfDay ## a time of day, on any day

  ClockSpan* = object
    ## When an activity may start: from `lo` (included) to `hi` (not), as the clock's text (none: open at that end).
    kind*: SpanKind
    utc*: bool
      ## the times are in UTC, not on the caller's clock (a date and time with a `Z`)
    lo*, hi*: Option[string]

  Moment = object ## one end as written: when it starts, and when the next one would
    kind: SpanKind
    utc: bool
    first, next: string

const
  clockFormat = "yyyy-MM-dd HH:mm:ss" ## SQLite's `datetime()`
  timeOfDayAt* = 11 ## where the time of day starts in the clock's text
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
  if t.year > 9999:
    # (what follows the last year that is written: five digits would come before four as text)
    return "9999-12-31 " & endOfDay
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

func momentOf(s: string, days = false): Option[Moment] =
  ## One end, as written; none if it is not a date, a date and time, or a time of day (`days`: a day, a month or a
  ## year).
  let utc = s.endsWith('Z')
  let clock = (if utc: s[0 ..^ 2] else: s)
  for (form, lasts) in dateForms:
    if (days and 'H' in form) or (utc and 'H' notin form):
      continue
    let t = readAs(clock, form)
    if t.isSome:
      {.cast(noSideEffect).}:
        return some(
          Moment(
            kind: skDate,
            utc: utc,
            first: clockText(t.get),
            next: clockText(t.get + lasts),
          )
        )
  if days:
    return none(Moment)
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

func spanOf(s: string, days: bool): Option[ClockSpan] =
  let e = ends(s)
  if e.isNone:
    let m = momentOf(s, days)
    if m.isNone:
      return none(ClockSpan)
    return some(
      ClockSpan(
        kind: m.get.kind, utc: m.get.utc, lo: some(m.get.first), hi: some(m.get.next)
      )
    )
  let (a, b) = e.get
  if a.len == 0 and b.len == 0:
    return none(ClockSpan)
  let lo =
    if a.len > 0:
      momentOf(a, days)
    else:
      none(Moment)
  let hi =
    if b.len > 0:
      momentOf(b, days)
    else:
      none(Moment)
  if (a.len > 0 and lo.isNone) or (b.len > 0 and hi.isNone):
    return none(ClockSpan)
  if lo.isSome and hi.isSome:
    if lo.get.kind != hi.get.kind or lo.get.utc != hi.get.utc:
      return none(ClockSpan)
    if lo.get.kind == skDate and lo.get.first >= hi.get.next:
      return none(ClockSpan)
  let known = if lo.isSome: lo.get else: hi.get
  some(
    ClockSpan(
      kind: known.kind,
      utc: known.utc,
      lo: (if lo.isSome: some(lo.get.first) else: none(string)),
      hi: (if hi.isSome: some(hi.get.next) else: none(string)),
    )
  )

func parseClockSpan*(s: string): Option[ClockSpan] =
  ## One time, or a range of them; none if it cannot be read, its ends are of different kinds, or a range of dates goes
  ## backwards.
  spanOf(s, false)

func parseDays*(s: string): Option[ClockSpan] =
  ## A day, a month or a year, or a range of them (`2025-11..2026-02`, `2025..`); none as `parseClockSpan`, and for a
  ## time of day or a time within a day.
  spanOf(s, true)

func isMixed*(s: string): bool =
  ## Whether `s` is a range whose ends can each be read, but are of different kinds (a date and a time of day).
  let e = ends(s)
  if e.isNone or e.get.lo.len == 0 or e.get.hi.len == 0:
    return false
  let (a, b) = (momentOf(e.get.lo), momentOf(e.get.hi))
  a.isSome and b.isSome and a.get.kind != b.get.kind

func isBackwards*(s: string): bool =
  ## Whether `s` is a range of dates whose ends can each be read, but whose first is after its last.
  let e = ends(s)
  if e.isNone or e.get.lo.len == 0 or e.get.hi.len == 0:
    return false
  let (a, b) = (momentOf(e.get.lo), momentOf(e.get.hi))
  a.isSome and b.isSome and a.get.kind == skDate and b.get.kind == skDate and
    a.get.first >= b.get.next

func passesMidnight*(span: ClockSpan): bool =
  ## Whether a span of times of day goes past midnight (`22:00..02:00`).
  span.kind == skTimeOfDay and span.lo.isSome and span.hi.isSome and
    span.lo.get >= span.hi.get

import std/[options, unittest]
import nimchoo/pkg/library/ui/clockspans

func span(kind: SpanKind, lo, hi: string): Option[ClockSpan] =
  some(
    ClockSpan(
      kind: kind,
      lo: (if lo.len > 0: some(lo) else: none(string)),
      hi: (if hi.len > 0: some(hi) else: none(string)),
    )
  )

suite "clock spans: a time is the whole of what it says":
  test "a year, a month, a day, a minute and a second, each from its start to the next":
    check parseClockSpan("2025") ==
      span(skDate, "2025-01-01 00:00:00", "2026-01-01 00:00:00")
    check parseClockSpan("2025-11") ==
      span(skDate, "2025-11-01 00:00:00", "2025-12-01 00:00:00")
    check parseClockSpan("2025-12") ==
      span(skDate, "2025-12-01 00:00:00", "2026-01-01 00:00:00")
    check parseClockSpan("2024-02-28") ==
      span(skDate, "2024-02-28 00:00:00", "2024-02-29 00:00:00")
    check parseClockSpan("2025-11-03T09:30") ==
      span(skDate, "2025-11-03 09:30:00", "2025-11-03 09:31:00")
    check parseClockSpan("2025-11-03 09:30") == parseClockSpan("2025-11-03T09:30")
    check parseClockSpan("2025-11-03T23:59:59") ==
      span(skDate, "2025-11-03 23:59:59", "2025-11-04 00:00:00")
  test "a date and time with a Z is in UTC; nothing else can be, nor half a range":
    let s = parseClockSpan("2025-11-03T09:30:05Z").get
    check s.utc and s.lo == some("2025-11-03 09:30:05") and
      s.hi == some("2025-11-03 09:30:06")
    check parseClockSpan("2025-11-03T09:30Z..2025-11-03T10:30Z").get.utc
    for wrong in ["2025-11-03Z", "2025Z", "14:00Z", "Z", "2025-11-03T09:30Z..2025-12"]:
      check parseClockSpan(wrong).isNone
  test "a time of day alone is that minute or second on any day; the last minute ends the day":
    check parseClockSpan("14:00") == span(skTimeOfDay, "14:00:00", "14:01:00")
    check parseClockSpan("06:00:30") == span(skTimeOfDay, "06:00:30", "06:00:31")
    check parseClockSpan("23:59") == span(skTimeOfDay, "23:59:00", "24:00:00")
  test "a range is from the start of one to the end of the other, either open":
    check parseClockSpan("2025-11..2026-02") ==
      span(skDate, "2025-11-01 00:00:00", "2026-03-01 00:00:00")
    check parseClockSpan("2025..") == span(skDate, "2025-01-01 00:00:00", "")
    check parseClockSpan("..2025-11-03") == span(skDate, "", "2025-11-04 00:00:00")
    check parseClockSpan("2025..2025") == parseClockSpan("2025")
  test "the last year there is ends after every time in it":
    for last in ["9999", "9999-12", "9999-12-31", "9999-12-31T23:59:59"]:
      let s = parseClockSpan("2025.." & last)
      check s.isSome and s.get.hi.get > "9999-12-31 23:59:59" and
        s.get.lo.get < s.get.hi.get
      check not isBackwards("2025.." & last)
    check parseClockSpan("06:00..09:00") == span(skTimeOfDay, "06:00:00", "09:01:00")
    check parseClockSpan("14:00..") == span(skTimeOfDay, "14:00:00", "")
  test "times of day may pass midnight; dates may not go backwards":
    let night = parseClockSpan("22:00..02:00")
    check night == span(skTimeOfDay, "22:00:00", "02:01:00") and night.get.passesMidnight
    check not parseClockSpan("06:00..09:00").get.passesMidnight
    check parseClockSpan("2026..2025").isNone and isBackwards("2026..2025")
    check not isBackwards("2025..2026")
  test "the two ends of a range are of one kind":
    check parseClockSpan("2025..14:00").isNone and isMixed("2025..14:00")
    check not isMixed("2025..2026")
  test "rubbish":
    for bad in [
      "", "..", "soon", "2025-13", "2025-02-30", "2025-1", "25", "24:00", "14:60",
      "9:30", "2025-11-03T25:00", "27/08/2018", "2025-11-03T09", "1..2..3", "....2025",
    ]:
      check parseClockSpan(bad).isNone
  test "days: a day, a month or a year, or a range of them; not a time within a day":
    check parseDays("2025") == parseClockSpan("2025")
    check parseDays("2025-11..2026-02") == parseClockSpan("2025-11..2026-02")
    check parseDays("..2025-11-03") == parseClockSpan("..2025-11-03")
    for bad in [
      "14:00", "2025-11-03T09:30", "2025-11-03 09:30", "2025..14:00", "2026..2025", "",
      "..",
    ]:
      check parseDays(bad).isNone

import std/[options, unittest]
import nimchoo/pkg/activity/activities/starts

func span(kind: StartKind, lo, hi: string): Option[StartSpan] =
  some(
    StartSpan(
      kind: kind,
      lo: (if lo.len > 0: some(lo) else: none(string)),
      hi: (if hi.len > 0: some(hi) else: none(string)),
    )
  )

suite "--starts: a time is the whole of what it says":
  test "a year, a month, a day, a minute and a second, each from its start to the next":
    check parseStart("2025") ==
      span(skDate, "2025-01-01 00:00:00", "2026-01-01 00:00:00")
    check parseStart("2025-11") ==
      span(skDate, "2025-11-01 00:00:00", "2025-12-01 00:00:00")
    check parseStart("2025-12") ==
      span(skDate, "2025-12-01 00:00:00", "2026-01-01 00:00:00")
    check parseStart("2024-02-28") ==
      span(skDate, "2024-02-28 00:00:00", "2024-02-29 00:00:00")
    check parseStart("2025-11-03T09:30") ==
      span(skDate, "2025-11-03 09:30:00", "2025-11-03 09:31:00")
    check parseStart("2025-11-03 09:30") == parseStart("2025-11-03T09:30")
    check parseStart("2025-11-03T23:59:59") ==
      span(skDate, "2025-11-03 23:59:59", "2025-11-04 00:00:00")
  test "a time of day alone is that minute or second on any day; the last minute ends the day":
    check parseStart("14:00") == span(skTimeOfDay, "14:00:00", "14:01:00")
    check parseStart("06:00:30") == span(skTimeOfDay, "06:00:30", "06:00:31")
    check parseStart("23:59") == span(skTimeOfDay, "23:59:00", "24:00:00")
  test "a range is from the start of one to the end of the other, either open":
    check parseStart("2025-11..2026-02") ==
      span(skDate, "2025-11-01 00:00:00", "2026-03-01 00:00:00")
    check parseStart("2025..") == span(skDate, "2025-01-01 00:00:00", "")
    check parseStart("..2025-11-03") == span(skDate, "", "2025-11-04 00:00:00")
    check parseStart("2025..2025") == parseStart("2025")
    check parseStart("06:00..09:00") == span(skTimeOfDay, "06:00:00", "09:01:00")
    check parseStart("14:00..") == span(skTimeOfDay, "14:00:00", "")
  test "times of day may pass midnight; dates may not go backwards":
    let night = parseStart("22:00..02:00")
    check night == span(skTimeOfDay, "22:00:00", "02:01:00") and night.get.passesMidnight
    check not parseStart("06:00..09:00").get.passesMidnight
    check parseStart("2026..2025").isNone and isBackwardsStart("2026..2025")
    check not isBackwardsStart("2025..2026")
  test "the two ends of a range are of one kind":
    check parseStart("2025..14:00").isNone and isMixed("2025..14:00")
    check not isMixed("2025..2026")
  test "rubbish":
    for bad in [
      "", "..", "soon", "2025-13", "2025-02-30", "2025-1", "25", "24:00", "14:60",
      "9:30", "2025-11-03T25:00", "27/08/2018", "2025-11-03T09", "1..2..3", "....2025",
    ]:
      check parseStart(bad).isNone

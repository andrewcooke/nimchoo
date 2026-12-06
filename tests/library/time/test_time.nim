import std/[times, unittest]
import nimchoo/pkg/library/time/time

suite "library: time":
  test "an instant is seconds since 1970, and a plain number is not one":
    check UnixTime(86400).toTime.utc.format("yyyy-MM-dd") == "1970-01-02"
    check not compiles(UnixTime(1) < 5)
    check UnixTime(10) - UnixTime(4) == 6 # (the difference is a number of seconds)
    check UnixTime(10) - 4 == UnixTime(6) and UnixTime(10) + 4 == UnixTime(14)
    check min(UnixTime(3), UnixTime(5)) == UnixTime(3) and
      max(UnixTime(3), UnixTime(5)) == UnixTime(5)
    check cmp(UnixTime(3), UnixTime(5)) < 0

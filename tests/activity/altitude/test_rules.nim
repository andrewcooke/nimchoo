import std/[options, unittest]
import nimchoo/pkg/activity/altitude/rules

suite "the categories of climb":
  test "by the gain, as strava does":
    check categoryNames == ["HC", "1", "2", "3", "4"]
      # (made from the thresholds: one list)
    check categoryFor(79.9).isNone
    check categoryFor(80) == some("4")
    check categoryFor(159) == some("4")
    check categoryFor(160) == some("3")
    check categoryFor(320) == some("2")
    check categoryFor(640) == some("1")
    check categoryFor(800) == some("HC")
    check categoryFor(2000) == some("HC")

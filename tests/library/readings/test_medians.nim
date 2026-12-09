import std/unittest
import nimchoo/pkg/library/readings/medians

suite "library: the median of the readings near each":
  test "of those within the half window either side, itself included; even counts take the middle two":
    let times = @[0'i64, 1, 2, 3, 10]
    let values = @[1.0, 5.0, 2.0, 100.0, 7.0]
    check medians(times, values, 1) == @[3.0, 2.0, 5.0, 51.0, 7.0]
    check medians(times, values, 100)[0] == 5.0
    check medians(newSeq[int64](), newSeq[float](), 15).len == 0

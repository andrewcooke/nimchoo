import std/unittest
import nimchoo/core/errors
import nimchoo/pkg/library/time/time
import nimchoo/pkg/spine/series/arrays

suite "series: the arrays":
  test "what is stored comes back exactly: the times, and the values as float64s":
    let times = @[UnixTime(1000), UnixTime(1001), UnixTime(1009), UnixTime(1300)]
    let values = @[-33.4489, 1e-7, 6378137.123456789, -0.0]
    let a = pack(times, values)
    check a.count == 4 and a.start == UnixTime(1000)
    check a.values.len == 8 * 4
    let back = unpack(a)
    check back.times == times and back.values == values

  test "a pair a time (a position): twice the values, in order":
    let times = @[UnixTime(5), UnixTime(6)]
    let values = @[-33.1, -70.2, -33.2, -70.3]
    check unpack(pack(times, values, 2), 2).values == values

  test "nothing to store is no arrays":
    check pack(newSeq[UnixTime](), newSeq[float]()).count == 0

  test "arrays that do not hold the count of readings their row says are a StoreError":
    var a = pack(@[UnixTime(1), UnixTime(2)], @[1.0, 2.0])
    a.values.setLen(15)
    expect StoreError:
      discard unpack(a)
    var b = pack(@[UnixTime(1), UnixTime(2)], @[1.0, 2.0])
    b.count = 3
    expect StoreError:
      discard unpack(b)

import std/[options, unittest]
import nimchoo/core/[errors, ids]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/activity/altitude/stored
import ../../support/climbdata

func heights(pairs: openArray[(int, float)]): seq[Sample] =
  for (t, m) in pairs:
    result.add (UnixTime(t), m)

suite "terrain heights stored":
  test "heights come back to the decimetre, below sea level too, with their times":
    let h =
      heights([(100, 612.34), (101, 612.3), (105, -4551.0), (106, 0.0), (300, 8848.9)])
    let back = unpack(pack(UnixTime(99), h))
    check back.len == h.len
    for i in 0 ..< h.len:
      check back[i].t == h[i].t
      check abs(back[i].v - h[i].v) <= 0.05 + 1e-9

  test "slowly changing ground takes about a byte a height":
    var h: seq[Sample]
    for i in 0 ..< 1000:
      h.add (UnixTime(1000 + i), 600.0 + float(i) * 0.05)
    let p = pack(UnixTime(1000), h)
    check p.heights.len == 1000 + 1 # (the first, 6,000 dm from 0, takes two)
    check p.gaps.len == 1000

  test "no heights: the row starts at the activity's first position":
    let p = pack(UnixTime(42), [])
    check p.count == 0 and p.start == UnixTime(42)
    check unpack(p).len == 0

  test "arrays that do not hold the count of their row are a StoreError":
    let p = pack(UnixTime(0), heights([(0, 1.0), (1, 2.0)]))
    var short = p
    short.heights = short.heights[0 .. 0]
    expect StoreError:
      discard unpack(short)
    var more = p
    more.count = 3
    expect StoreError:
      discard unpack(more)
    var huge = p
    huge.count = 1_000_000_000
    expect StoreError:
      discard unpack(huge)

  test "written once (a second write keeps the first), read back; none for an activity that has none yet":
    let s = fresh("terrain-stored")
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0), withTerrain = false)
    let id = ActivityId(1)
    check readHeights(s.db, id).isNone
    let h = heights([(1000, 100.0), (1001, 100.5)])
    writeHeights(s.db, id, UnixTime(1000), h)
    check readHeights(s.db, id) == some(h)
    writeHeights(s.db, id, UnixTime(1000), heights([(1000, 7.0)]))
      # (another nch catching up at the same time: the same heights, from the same tiles)
    check readHeights(s.db, id) == some(h)

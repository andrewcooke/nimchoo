import std/[strutils, unittest]
import nimchoo/core/[errors, ids]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/activity/altitude/stored
import nimchoo/pkg/activity/climbs/work
import ../../support/[climbdata, invariants, userdata]

suite "climbs: working them out":
  test "a ride with a climb makes a climb and an effort; asking again does nothing":
    let s = fresh("first")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    let w = workOut(s)
    check w == Worked(activities: 1, sectors: 1, efforts: 1)
    check s.count("sector") == 1 and s.count("effort") == 1 and
      s.count("climbs_done") == 1
    check abs(s.db.scalar(float, "select gain_m from climb") - 118.0) < 3.0
    check abs(s.db.scalar(float, "select gradient_pct from climb") - 4.0) < 0.2
    check s.db.scalar(int, "select found_epoch from sector") == 1000000
    check abs(s.db.scalar(float, "select elapsed_s from effort") - 600.0) < 5.0
      # 3 km at 5 m/s
    check abs(s.db.scalar(float, "select start_m from effort") - 1500.0) < 10.0
      # (the ride starts 500 m before the road does, which climbs from 1 km)
    check workOut(s) == Worked()

  test "another nch working out the same rides meanwhile does not stop this one, nor do them twice":
    let s = fresh("two-writers")
    defer:
      s.close()
    for (name, start) in [("one", 1_000_000), ("two", 2_000_000), ("three", 3_000_000)]:
      addRide(s, "default", name, start, 5.0, eastbound(5.0))
    let other = s.another()
    defer:
      other.close()
    var otherWorked = Worked()
    let progress = proc(done, total: int, soFar: Worked) {.closure, raises: [].} =
      if done == 1:
        # (after the first ride, the other does the rest: this one read them as to do)
        try:
          otherWorked = workOut(other)
        except StoreError:
          discard
    let w = workOut(s, progress)
    check otherWorked.activities == 2 and w.activities == 1
    check s.count("climbs_done") == 3 and s.count("sector") == 1 and
      s.count("effort") == 3

  test "another ride, by another user, is a pass over the same sector, not a new one":
    let s = fresh("second")
    defer:
      s.close()
    addUser(s.path, "bob")
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "bob", "two", 2_000_000, 4.0, eastbound(4.0))
    let w = workOut(s)
    check w == Worked(activities: 2, sectors: 1, efforts: 2)
    check s.count("sector") == 1
    let fast =
      s.db.scalar(float, "select elapsed_s from effort order by start_epoch limit 1")
    let slow = s.db.scalar(
      float, "select elapsed_s from effort order by start_epoch desc limit 1"
    )
    check abs(slow / fast - 1.25) < 0.02 # 4 m/s against 5 m/s
    # ... and they are ranked by the time
    check s.db.scalar(
      int64, "select e.activity_id from effort e order by e.elapsed_s limit 1"
    ) == s.db.scalar(int64, "select id from activity where start_epoch = 1000000")

  test "a ride without the device's altitude finds its climbs in the terrain's, and is matched as any other":
    let s = fresh("noalt")
    defer:
      s.close()
    addRide(s, "default", "early", 500_000, 5.0, eastbound(5.0), withAltitude = false)
      # (its altitude is the terrain's, smoothed: altitude/blend)
    addRide(s, "default", "later", 1_000_000, 5.0, eastbound(5.0))
    let w = workOut(s)
    check w.sectors == 1 and w.efforts == 2
    check s.db.scalar(int, "select found_epoch from sector") == 500_000
    check s.db.scalar(int, "select count(distinct activity_id) from effort") == 2
    addRide(s, "default", "third", 3_000_000, 5.0, eastbound(5.0), withAltitude = false)
    check workOut(s) == Worked(activities: 1, sectors: 0, efforts: 0)
      # (its effort is the matching's, before)
    check s.db.scalar(int, "select count(distinct activity_id) from effort") == 3

  test "a ride without the heights of the ground waits until they are stored, and those after it do not":
    let s = fresh("waits")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "two", 2_000_000, 5.0, eastbound(5.0), withTerrain = false)
    addRide(s, "default", "three", 3_000_000, 5.0, eastbound(5.0))
    check workOut(s) == Worked(activities: 2, sectors: 1, efforts: 3, waiting: 1)
      # (the new climb is matched against every ride, one that waits for its climbs too)
    check workOut(s) == Worked(waiting: 1)
    var heights: seq[Sample]
    for i, x in eastbound(5.0):
      heights.add (UnixTime(2_000_000 + i), altitude(x))
    writeHeights(s.db, ActivityId(2), UnixTime(2_000_000), heights)
    check workOut(s) == Worked(activities: 1, sectors: 0, efforts: 0)
    check s.count("sector") == 1 and s.count("effort") == 3

  test "the first ride on a climb waits: the climb is cut from the next, and is not made again when the first is done":
    let s = fresh("waitsfirst")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0), withTerrain = false)
    addRide(s, "default", "two", 2_000_000, 5.0, eastbound(5.0))
    check workOut(s) == Worked(activities: 1, sectors: 1, efforts: 2, waiting: 1)
    var heights: seq[Sample]
    for i, x in eastbound(5.0):
      heights.add (UnixTime(1_000_000 + i), altitude(x))
    writeHeights(s.db, ActivityId(1), UnixTime(1_000_000), heights)
    check workOut(s) == Worked(activities: 1, sectors: 0, efforts: 0)
    check s.count("sector") == 1 and s.count("effort") == 2

  test "a climb along a sector of another kind is a climb of its own, not that sector again":
    let s = fresh("otherkind")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    discard workOut(s)
    s.db.execute("delete from climb")
      # (the sector is now of another kind: a segment, say)
    addRide(s, "default", "two", 2_000_000, 5.0, eastbound(5.0))
    check workOut(s).sectors == 1
    check s.count("sector") == 2 and s.count("climb") == 1

  test "a ride that is older than those already looked at is dealt with in its turn":
    let s = fresh("older")
    defer:
      s.close()
    addRide(s, "default", "later", 2_000_000, 5.0, eastbound(5.0))
    discard workOut(s)
    addRide(s, "default", "older", 1_000_000, 4.0, eastbound(4.0))
      # imported afterwards, started before
    let w = workOut(s)
    check w == Worked(activities: 1, sectors: 0, efforts: 0)
      # the sector stays as it was found (and the matching gave the older ride its effort)
    check s.db.scalar(int, "select found_epoch from sector") == 2000000
    check s.count("effort") == 2

  test "laps over a climb are separate efforts":
    let s = fresh("laps")
    defer:
      s.close()
    let xs = eastbound(5.0)
    var back: seq[float]
    var x = 6500.0
    while x >= -500.0:
      back.add x
      x -= 5.0
    let lap = xs & back & xs
    addRide(s, "default", "laps", 1_000_000, 5.0, lap)
    let w = workOut(s)
    check w.sectors == 1 and w.efforts == 2 # up, down (no climb), up again
    check s.db.scalar(
      int, "select count(*) from effort where elapsed_s between 580 and 600"
    ) == 2

  test "a ride that stops short of a stored climb's finish makes a climb of its own, and the earlier ride is matched to it":
    let s = fresh("short")
    defer:
      s.close()
    addRide(s, "default", "long", 1_000_000, 5.0, eastbound(5.0)) # up the whole 3 km
    addRide(s, "default", "short", 2_000_000, 5.0, eastbound(5.0, to0 = 3500.0))
      # stops 500 m before the top
    let w = workOut(s)
    check w.sectors == 2
    check s.count("sector") == 2
    # the long ride earned an effort on both (it crosses the gates of the shorter one), the short ride on its own only
    check s.db.scalar(int, "select count(*) from effort where sector_id = 1") == 1
    check s.db.scalar(int, "select count(*) from effort where sector_id = 2") == 2
    check s.db.scalar(
      int, "select length_m between 2800 and 3200 from sector where id = 1"
    ) == 1 # the whole climb
    check s.db.scalar(
      int, "select length_m between 2200 and 2700 from sector where id = 2"
    ) == 1 # up to where the short ride stopped
  test "the same short ride again is that climb again, not a third":
    let s = fresh("shortagain")
    defer:
      s.close()
    addRide(s, "default", "long", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "short", 2_000_000, 5.0, eastbound(5.0, to0 = 3500.0))
    addRide(s, "default", "short2", 3_000_000, 5.0, eastbound(5.0, to0 = 3500.0))
    discard workOut(s)
    check s.count("sector") == 2
    check s.db.scalar(int, "select count(*) from effort where sector_id = 2") == 3
  test "a longer ride after a shorter one crosses its gates and makes no sector (the shorter climb is the common part)":
    let s = fresh("longafter")
    defer:
      s.close()
    addRide(s, "default", "short", 1_000_000, 5.0, eastbound(5.0, to0 = 3500.0))
    addRide(s, "default", "long", 2_000_000, 5.0, eastbound(5.0))
    let w = workOut(s)
    check w.sectors == 1 and s.count("sector") == 1
    check s.db.scalar(int, "select count(*) from effort where sector_id = 1") == 2
  test "rides elsewhere have nothing to do with it":
    let s = fresh("elsewhere")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "north", 2_000_000, 5.0, eastbound(5.0), northM = 5000.0)
    let w = workOut(s)
    check w.activities == 2 and w.sectors == 2 # the other road has its own climb
    check s.count("effort") == 2 and
      s.db.scalar(int, "select count(distinct sector_id) from effort") == 2

  test "activities with nothing to look at are recorded, and not looked at again":
    let s = fresh("empty")
    defer:
      s.close()
    fill(s, "fill") # one coordinate: no ride
    addRide(s, "default", "flat", 1_000_000, 5.0, @[0.0, 5.0])
    check workOut(s) == Worked(activities: 2, sectors: 0, efforts: 0)
    check s.count("climbs_done") == 2
    check workOut(s) == Worked()

  test "the count says how many names given by hand would be lost":
    let s = fresh("manual")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    discard workOut(s)
    check countClimbs(s).manual == 0
    check describe(countClimbs(s)) == "1 climb and 1 effort (of every user)"
    s.db.execute("update sector set name = 'Mine', manual = 1")
    check countClimbs(s) == Counts(sectors: 1, efforts: 1, manual: 1)
    check describe(countClimbs(s)) ==
      "1 climb and 1 effort (of every user); 1 name given by hand goes with them"
    check describe(Counts(sectors: 9, efforts: 20, manual: 3)).endsWith(
      "; 3 names given by hand go with them"
    )
  test "clearing starts again":
    let s = fresh("clear")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    discard workOut(s)
    check countClimbs(s) == Counts(sectors: 1, efforts: 1)
    clearClimbs(s)
    check countClimbs(s) == Counts()
    check s.count("climbs_done") == 0 and s.count("activity") == 1 # the rides stay
    check workOut(s) == Worked(activities: 1, sectors: 1, efforts: 1)

  test "progress is reported":
    let s = fresh("progress")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "two", 2_000_000, 5.0, eastbound(5.0))
    var seen: seq[(int, int)]
    var counts: seq[Worked]
    discard workOut(
      s,
      proc(done, total: int, soFar: Worked) {.closure, raises: [].} =
        seen.add (done, total)
        counts.add soFar
      ,
    )
    check seen == @[(1, 2), (2, 2)]
    check counts[0].activities == 1 and counts[0].sectors == 1 # the counts so far
    check counts[1].activities == 2 and counts[1].efforts == 2

suite "climbs: stretches of riding":
  # the ride starts 500 m before the road does and goes 5 m/s: point 600 is 2.5 km along, the middle of the climb
  test "no effort or climb crosses a break in the middle of the climb":
    let s = fresh("break")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0), breaksAfter = @[600])
    discard workOut(s)
    check s.db.scalar(int, "select count(*) from ride_break where kind = 'manual'") == 1
    # nothing was made across it: the invariant that nimble invariants checks on real data
    for line in violations(s.db):
      check not line.startsWith("every effort lies within one stretch")
    # and the whole 3 km climb was not found: each half is shorter
    check s.db.scalar(int, "select count(*) from sector where length_m > 2500") == 0

  test "the same ride in one stretch finds the whole climb":
    let s = fresh("nobreak")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    discard workOut(s)
    check s.db.scalar(int, "select count(*) from sector where length_m > 2500") == 1

  test "a ride that has a break before the climb still finds it, with its effort":
    let s = fresh("breakbefore")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0), breaksAfter = @[100])
    check workOut(s) == Worked(activities: 1, sectors: 1, efforts: 1)
    for line in violations(s.db):
      check not line.startsWith("every effort lies within one stretch")

  test "an effort's start is measured from the start of the ride, not of its stretch":
    let whole = fresh("startwhole")
    defer:
      whole.close()
    addRide(whole, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    discard workOut(whole)
    let broken = fresh("startbroken")
    defer:
      broken.close()
    addRide(
      broken, "default", "one", 1_000_000, 5.0, eastbound(5.0), breaksAfter = @[100]
    )
    discard workOut(broken)
    let a = whole.db.scalar(float, "select start_m from effort")
    let b = broken.db.scalar(float, "select start_m from effort")
    check a > 400
    check abs(a - b) < 20 # (the step across the break, not ridden, is left out)

  test "an earlier ride with a break is matched, stretch by stretch, against a later sector":
    let s = fresh("earlier")
    defer:
      s.close()
    # the first ride is broken in the middle of the climb: it makes no 3 km climb and no effort across the break;
    # the second ride is whole and makes the sector; the first, being earlier and near it, gets no effort on it,
    # because the pass is not within one of its stretches
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0), breaksAfter = @[600])
    addRide(s, "default", "two", 2_000_000, 5.0, eastbound(5.0))
    discard workOut(s)
    check s.db.scalar(
      int,
      "select count(*) from effort e join sector c on c.id = e.sector_id where c.length_m > 2500",
    ) == 1
    for line in violations(s.db):
      check not line.startsWith("every effort lies within one stretch")

import std/[options, os, sequtils, times, unittest]
import nimchoo/core/ids
import nimchoo/pkg/resource/db/[sqltext, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/ranks/ranks
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[shims, userdata]

let dir = getTempDir() / "nch-test-ranks"

proc fresh(name: string, rides: int): (Session, seq[ActivityId]) =
  ## A database with the rides, and a table of figures for them.
  removeDir(dir / name)
  let s = openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )
  for k in 0 ..< rides:
    fill(s, $k)
  s.db.execute(
    "create temp table figures(grp integer, activity_id integer, at_epoch real, figure real)"
  )
  (s, s.db.query(ActivityId, "select id from activity order by id"))

proc figure(s: Session, ride: ActivityId, at, figure: float, group = 1) =
  s.db.execute(
    "insert into figures values (:grp, :ride, :at, :figure)",
    grp = group,
    ride = ride,
    at = at,
    figure = figure,
  )

func ranked(better = btLower): Ranked[int64] =
  Ranked[int64](rows: sqlOf("select * from figures"), better: better)

func rideFigure(better = btHigher): RideFigure =
  ## The figures of group 1, as one figure a ride.
  RideFigure(
    rows: sqlOf("select activity_id, at_epoch, figure from figures where grp = 1"),
    better: better,
  )

proc at(y: int, m: Month, d: MonthdayRange): float =
  dateTime(y, m, d, zone = utc()).toTime.toUnixFloat

proc place(rank, total: int): Option[Place] =
  some(Place(rank: rank, total: total))

let now = dateTime(2026, mJun, 15, zone = utc()).toTime

suite "ranks: the places of a figure by period":
  test "all time and the last twelve months, back from today and from the figure, among the rider's own figures":
    let (s, rides) = fresh("periods", 3)
    defer:
      s.close()
    s.figure(rides[0], at(2024, mMar, 1), 100)
    s.figure(rides[1], at(2025, mSep, 1), 90)
    s.figure(rides[2], at(2026, mFeb, 1), 120)
    s.figure(rides[2], at(2026, mFeb, 1) + 1000, 80) # (a second lap)
    # another rider, better than all of them, does not count
    s.db.execute("insert into user(name) values ('other')")
    s.db.execute(
      "insert into file(user_id, name, sha256, imported_epoch) values (2, 'o', 'o', 0)"
    )
    s.db.execute(
      """insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch)
         values (last_insert_rowid(), 0, 0, 10, 0, 10)"""
    )
    s.figure(
      s.db.scalar(ActivityId, "select max(id) from activity"), at(2026, mJan, 2), 50
    )
    let c = standings(s, ranked(), rides[2], now)
    check c.len == 2
    check c[0].figure == 120 and
      c[0].places == [place(3, 3), place(2, 2), place(4, 4), place(3, 3)]
      # (then: the lap after it had not happened, and the first ride was over a year before)
    check c[1].places == [place(1, 4), place(1, 3), place(1, 4), place(1, 3)]
    let a = standings(s, ranked(), rides[0], now)
    check a.len == 1 and
      a[0].places == [place(1, 1), place(1, 1), place(3, 4), none(Place)]
      # (outside the twelve months up to today: no place there)
    check standings(s, ranked(), ActivityId(99), now).len == 0

  test "a rider's figures in a group, the best first, each with the places a ride's figures have":
    let (s, rides) = fresh("group", 3)
    defer:
      s.close()
    s.figure(rides[0], at(2024, mMar, 1), 100)
    s.figure(rides[1], at(2025, mSep, 1), 90)
    s.figure(rides[2], at(2026, mFeb, 1), 120)
    s.figure(rides[2], at(2026, mFeb, 1) + 1000, 80)
    s.figure(rides[0], at(2024, mMar, 1), 10, group = 2) # (another group)
    let g = standingsIn(s, ranked(), 1'i64, s.userId, now)
    check g.mapIt(it.figure) == @[80.0, 90, 100, 120]
    check g.mapIt(it.ride) == @[rides[2], rides[1], rides[0], rides[2]]
    for r in rides:
      for one in standings(s, ranked(), r, now):
        if one.group == 1:
          check g.filterIt(it.ride == r and it.at == one.at)[0].places == one.places
    check standingsIn(s, ranked(btHigher), 1'i64, s.userId, now)[0].figure == 120
    check standingsIn(s, ranked(), 3'i64, s.userId, now).len == 0
  test "two rides with a figure that began at once are two, each with its own places":
    for later in [60.0, 63.0]:
      # (one ride recorded by two devices: the same time, or nearly)
      let (s, rides) = fresh("atonce", 3)
      defer:
        s.close()
      s.figure(rides[0], at(2026, mJan, 1), 60)
      s.figure(rides[1], at(2026, mJan, 1), later)
      s.figure(rides[2], at(2026, mFeb, 1), 90)
      let g = standingsIn(s, ranked(), 1'i64, s.userId, now)
      check g.mapIt(it.ride) == rides and g.mapIt(it.figure) == @[60.0, later, 90]
      check g[0].places[pdAllTime] == place(1, 3)
      check g[1].places[pdAllTime] == place((if later == 60: 1 else: 2), 3)
      for k, r in rides:
        check standings(s, ranked(), r, now)[0].places == g[k].places

  test "equal figures share a place":
    let (s, rides) = fresh("ties", 2)
    defer:
      s.close()
    s.figure(rides[0], at(2026, mJan, 1), 60)
    s.figure(rides[1], at(2026, mFeb, 1), 60)
    check standings(s, ranked(), rides[0], now)[0].places ==
      [place(1, 1), place(1, 1), place(1, 2), place(1, 2)]
    check standings(s, ranked(), rides[1], now)[0].places ==
      [place(1, 2), place(1, 2), place(1, 2), place(1, 2)]

  test "the higher is the better when the figures say so":
    let (s, rides) = fresh("higher", 2)
    defer:
      s.close()
    s.figure(rides[0], at(2026, mJan, 1), 40)
    s.figure(rides[1], at(2026, mFeb, 1), 60)
    check standings(s, ranked(btHigher), rides[1], now)[0].places[pdAllTime] ==
      place(1, 2)
    check standings(s, ranked(btLower), rides[1], now)[0].places[pdAllTime] ==
      place(2, 2)

  test "a figure is ranked only among those of its group, and the groups come in order":
    let (s, rides) = fresh("groups", 2)
    defer:
      s.close()
    s.figure(rides[0], at(2026, mJan, 1), 10, group = 2)
    s.figure(rides[1], at(2026, mFeb, 1), 50, group = 2)
    s.figure(rides[1], at(2026, mFeb, 1), 90, group = 1)
    let c = standings(s, ranked(), rides[1], now)
    check c.len == 2
    check c[0].group == 1 and c[0].places[pdAllTime] == place(1, 1)
    check c[1].group == 2 and c[1].places[pdAllTime] == place(2, 2)

  test "the twelve months up to a figure are 365 days, a leap year or not":
    let (s, rides) = fresh("year", 3)
    defer:
      s.close()
    s.figure(rides[0], at(2023, mMar, 2), 50)
      # (just in: 365 days across 29 February 2024)
    s.figure(rides[1], at(2023, mMar, 2) - 1, 40)
      # (just out, though a calendar year back)
    s.figure(rides[2], at(2024, mMar, 1), 60)
    check standings(s, ranked(), rides[2], now)[0].places[pdThenTwelveMonths] ==
      place(2, 2)

  test "a figure is ranked only among those of rides of the same sport, the first part of the tag, however typed":
    let (s, rides) = fresh("sport", 4)
    defer:
      s.close()
    for (ride, tag) in [
      (rides[0], "sport:cycling:road"),
      (rides[1], "sport:Cycling"),
      (rides[2], "sport:running"),
    ]:
      s.db.addTag(ride, tag)
    for k, ride in rides:
      s.figure(ride, at(2026, mJan, 1) + float(k), 60 - float(k))
    check standings(s, ranked(), rides[0], now)[0].places[pdAllTime] == place(2, 2)
      # (with the other cycling, typed "Cycling": not the running, nor the ride with no sport)
    check standings(s, ranked(), rides[2], now)[0].places[pdAllTime] == place(1, 1)
    check standings(s, ranked(), rides[3], now)[0].places[pdAllTime] == place(1, 1)

suite "ranks: a figure of the whole ride":
  test "its places, as a group's; none for a ride without one":
    let (s, rides) = fresh("ride-figure", 3)
    defer:
      s.close()
    s.figure(rides[0], at(2026, mJan, 1), 10)
    s.figure(rides[1], at(2026, mJan, 2), 20)
    s.figure(rides[1], at(2026, mJan, 2), 99, group = 2) # (not the ride's figure)
    check standing(s, rideFigure(), rides[0], now).get.places[pdAllTime] == place(2, 2)
    check standing(s, rideFigure(), rides[1], now).get.places[pdThen] == place(1, 2)
    check standing(s, rideFigure(), rides[2], now).isNone

suite "ranks: the totals up to a figure":
  test "added up, in each period as the places count it, the ride's own included, of its rider and sport":
    let (s, rides) = fresh("totals", 4)
    defer:
      s.close()
    s.db.addTag(rides[3], "sport:running")
    for (ride, t) in [
      (rides[0], at(2024, mMar, 1)),
      (rides[1], at(2025, mSep, 1)),
      (rides[2], at(2026, mFeb, 1)),
      (rides[3], at(2026, mJan, 1)),
    ]:
      s.db.execute(
        "update activity_all set start_epoch = :t where id = :r", t = t, r = ride
      )
    s.figure(rides[0], at(2024, mMar, 1), 10)
    s.figure(rides[1], at(2025, mSep, 1), 20)
    s.figure(rides[2], at(2026, mFeb, 1), 40)
    s.figure(rides[3], at(2026, mJan, 1), 1000) # (another sport)
    check totals(s, rideFigure(), rides[1], now) ==
      [some(30.0), some(20.0), some(70.0), some(60.0)]
      # (up to the ride; the 12 months up to it; all; the 12 months up to today)
    check totals(s, rideFigure(), rides[0], now)[pdTwelveMonths] == some(60.0)
    check totals(s, rideFigure(), rides[0], now)[pdThenTwelveMonths] == some(10.0)

suite "ranks: the rule of the periods, for figures in hand":
  test "counts says what the database's places count, in every period":
    # figures a month apart over three years, each ranked by the database and by `counts`
    let (s, rides) = fresh("counts", 36)
    defer:
      s.close()
    var ats: seq[float]
    for k, r in rides:
      let a = at(2023, mJul, 1) + float(k) * 30.5 * 86400
      ats.add a
      s.figure(r, a, float((k * 7) mod 36)) # (an order unlike the time's)
    for k, r in rides:
      let c = standings(s, ranked(), r, now)
      for p in Period:
        var better, total = 0
        for j, o in ats:
          if counts(p, o, ats[k], now.toUnixFloat):
            inc total
            if (j * 7) mod 36 < (k * 7) mod 36:
              inc better
        let expected =
          if counts(p, ats[k], ats[k], now.toUnixFloat):
            place(better + 1, total)
          else:
            none(Place)
        check c[0].places[p] == expected

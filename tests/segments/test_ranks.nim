import std/[options, os, times, unittest]
import nimchoo/core/ids
import nimchoo/packages/db/statement
import nimchoo/packages/segments/ranks
import nimchoo/packages/user/session
from nimchoo/registry import allFragments, allAccess
import ../support/[climbrows, userdata]

let dir = getTempDir() / "nch-test-segments-ranks"

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(dir / name / "x.db", allFragments, access = allAccess)

proc at(y: int, m: Month, d: MonthdayRange): float =
  dateTime(y, m, d, zone = utc()).toTime.toUnixFloat

proc effort(s: Session, ride: ActivityId, start, elapsed: float) =
  s.db.execute(
    """insert into effort(segment_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
       values (1, :ride, :start, :finish, :elapsed, 0)""",
    ride = ride,
    start = start,
    finish = start + elapsed,
    elapsed = elapsed,
  )

proc place(rank, total: int): Option[Place] =
  some(Place(rank: rank, total: total))

suite "segments: the places of an effort by period and at the time":
  test "all time, this year, the last twelve months and at the time, among the rider's own efforts":
    let s = fresh("periods")
    defer:
      s.close()
    for tag in ["a", "b", "c"]:
      fill(s, tag)
    let rides = s.db.query(ActivityId, "select id from activity order by id")
    s.db.execute("insert into segment(length_m) values (1000)")
    s.db.climbOfLast(50.0, 5.0)
    s.effort(rides[0], at(2024, mMar, 1), 100)
    s.effort(rides[1], at(2025, mSep, 1), 90)
    s.effort(rides[2], at(2026, mFeb, 1), 120)
    s.effort(rides[2], at(2026, mFeb, 1) + 1000, 80) # (a second lap)
    # another rider, faster than all of them, does not count
    s.db.execute("insert into user(name) values ('other')")
    s.db.execute(
      "insert into file(user_id, name, sha256, imported_epoch) values (2, 'o', 'o', 0)"
    )
    s.db.execute(
      """insert into activity(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch)
         values (last_insert_rowid(), 0, 0, 10, 0, 10)"""
    )
    s.effort(
      s.db.scalar(ActivityId, "select max(id) from activity"), at(2026, mJan, 2), 50
    )
    let now = dateTime(2026, mJun, 15, zone = utc()).toTime
    let c = standings(s, rides[2], now, utc())
    check c.len == 2
    check c[0].elapsed == 120 and c[0].places == [place(4, 4), place(2, 2), place(3, 3)]
    check c[0].atTheTime == Place(rank: 3, total: 3)
      # (the lap after it had not happened)
    check c[1].places == [place(1, 4), place(1, 2), place(1, 3)]
    check c[1].atTheTime == Place(rank: 1, total: 4)
    let a = standings(s, rides[0], now, utc())
    check a.len == 1 and a[0].places == [place(3, 4), none(Place), none(Place)]
      # (outside this year and the last twelve months: no place there)
    check a[0].atTheTime == Place(rank: 1, total: 1)
    check standings(s, ActivityId(99), now, utc()).len == 0

  test "equal times share a place; the year begins where the rider is":
    let s = fresh("ties")
    defer:
      s.close()
    for tag in ["a", "b"]:
      fill(s, tag)
    let rides = s.db.query(ActivityId, "select id from activity order by id")
    s.db.execute("insert into segment(length_m) values (1000)")
    s.db.climbOfLast(50.0, 5.0)
    let newYear = at(2026, mJan, 1)
    s.effort(rides[0], newYear - 3600, 60)
      # 23:00 on 31 December in UTC, already the new year at UTC+2
    s.effort(rides[1], newYear + 3600, 60)
    let now = dateTime(2026, mJun, 15, zone = utc()).toTime
    let east = newTimezone(
      "UTC+2",
      proc(t: Time): ZonedTime =
        ZonedTime(time: t, utcOffset: -7200),
      proc(t: Time): ZonedTime =
        ZonedTime(time: t - initDuration(hours = 2), utcOffset: -7200),
    )
    check standings(s, rides[0], now, utc())[0].places[pdThisYear].isNone
    check standings(s, rides[0], now, east)[0].places[pdThisYear] == place(1, 2)
    check standings(s, rides[1], now, utc())[0].places[pdAllTime] == place(1, 2)

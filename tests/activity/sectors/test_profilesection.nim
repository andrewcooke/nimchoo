import std/[options, sequtils, unittest]
import nimchoo/core/[extension, ids, line]
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/sectorkind
import nimchoo/pkg/activity/sectors/profilesection
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import extensions
import ../../support/[climbdata, climbrows]

let section = sectorProfileSection(climbKind)

proc effort(s: Session, ride: ActivityId, at, elapsed: float) =
  s.db.execute(
    """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
       values (1, :ride, :at, :finish, :elapsed, 0)""",
    ride = ride,
    at = at,
    finish = at + elapsed,
    elapsed = elapsed,
  )

proc world(name: string): (Session, seq[ActivityId]) =
  ## The climb of the road (its 3km up), three rides over it at 5, 10 and 5 m/s, the last with no heights of the ground.
  let s = fresh(name)
  let user = s.db.scalar(string, "select name from user")
  for (tag, startT, speed, terrain) in [
    ("slow", 1_000_000, 5.0, true),
    ("fast", 2_000_000, 10.0, true),
    ("blind", 3_000_000, 5.0, false),
  ]:
    s.addRide(
      user,
      tag,
      startT,
      speed,
      toSeq(0 .. int(5000 / speed)).mapIt(float(it) * speed),
      withTerrain = terrain,
    )
  s.db.execute("insert into sector(length_m, name) values (3000, 'Road')")
  s.db.climbOfLast(120.0, 4.0)
  let rides = s.db.query(ActivityId, "select id from activity order by start_epoch")
  s.effort(rides[0], 1_000_150, 650) # (from 250m further back)
  s.effort(rides[1], 2_000_100, 300)
  s.effort(rides[2], 3_000_200, 600)
  (s, rides)

suite "sectors: the profile of a sector, above the efforts on it":
  test "each kind offers it to the summary of its subject, before its efforts, which are about it":
    for subject in ["climbs", "segments"]:
      let names = extensions
        .get(summarySectionPoint)
        .filterIt(it.subject == subject)
        .mapIt(it.name)
      check names == @["profile", "efforts"]

  test "the heights and the length, then the picture: of the fastest, or of the ride the summary was opened from":
    let (s, rides) = world("sector-profile")
    defer:
      s.close()
    let ps = section.read(s, extensions, 1)
    check ps.mapIt(it.kind) == @[bkHeadline, bkDrawing]
    check ps[0].lineOf.text == "profile: 100..220m@3.0km, 4.0%..4.0%"
    proc shown(source: Option[Thing], at: float): seq[Line] =
      let chosen =
        if at > 0:
          some(Extent(start: at, finish: at + 1))
        else:
          none(Extent)
      ps[1].draw(80, unbounded, source)(chosen).lines

    proc ride(k: int): Option[Thing] =
      some(Thing(subject: "activities", id: int64(rides[k])))

    let (slow, fast) = (shown(none(Thing), 1_000_150), shown(none(Thing), 2_000_100))
    check slow != fast
    check shown(none(Thing), 0) == fast
    check shown(ride(1), 0) == fast
    # (the profile of the ride it was opened from; the gap is then beside it, so it is level)
    check shown(ride(0), 0)[0 .. ^3] == slow[0 .. ^3] and shown(ride(0), 0) != slow
    check shown(ride(0), 0) == shown(ride(0), 1_000_150)
    check shown(ride(2), 0) == fast # (without heights: as with none)
    check shown(some(Thing(subject: "tags", id: int64(rides[0]))), 0) == fast

  test "nothing with no heights of the ground for any of its rides":
    let (s, rides) = world("sector-no-profile")
    defer:
      s.close()
    s.db.execute("delete from effort where activity_id <> :ride", ride = rides[2])
    check section.read(s, extensions, 1).len == 0

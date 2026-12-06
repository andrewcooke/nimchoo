import std/[options, os, sequtils, times, unittest]
import nimchoo/core/[extension, ids, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/segments/[places, ranks]
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[climbrows, userdata]

let dir = getTempDir() / "nch-test-segments-section"

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

let section = extensions.get(summarySectionPoint).filterIt(it.name == "efforts")[0]

proc forms(s: Session, ride: ActivityId): seq[seq[Line]] =
  section.read(s, extensions, int64(ride))

proc drawn(s: Session, ride: ActivityId): Option[seq[Line]] =
  ## The first form, the tables.
  let f = s.forms(ride)
  if f.len > 0:
    some(f[0])
  else:
    none(seq[Line])

proc styles(l: Line): seq[string] =
  for sp in l:
    for st in sp.styles:
      result.add $st

suite "segments: the medals of a place":
  test "gold, silver and bronze for the first three among at least three; the theme's styles":
    check Place(rank: 1, total: 3).medal == some(mdGold)
    check Place(rank: 2, total: 40).medal == some(mdSilver)
    check Place(rank: 3, total: 3).medal == some(mdBronze)
    check Place(rank: 4, total: 40).medal.isNone
    check Place(rank: 1, total: medalAmong - 1).medal.isNone
      # (the first ride over a segment is 1 of 1)
    for m in Medal:
      check $m.style in programStyles
  test "a place written":
    check placeText(Place(rank: 3, total: 40)) == "3/40"

suite "segments: the efforts of a ride in the summary":
  test "each effort under its kind's headings, with its time, its places and their medals":
    let s = fresh("section")
    defer:
      s.close()
    for tag in ["a", "b", "c"]:
      fill(s, tag)
    let rides = s.db.query(ActivityId, "select id from activity order by id")
    s.db.execute("insert into segment(length_m, name) values (1500, 'Cuesta')")
    s.db.climbOfLast(120.0, 8.0, some("3"))
    let recent = getTime().toUnixFloat - 30 * 86400.0
    for k, elapsed in [100.0, 90.0, 80.0]:
      s.db.execute(
        """insert into effort(segment_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
           values (1, :ride, :start, :finish, :elapsed, 0)""",
        ride = rides[k],
        start = recent + float(k) * 86400,
        finish = recent + float(k) * 86400 + elapsed,
        elapsed = elapsed,
      )
    let fastest = s.drawn(rides[2]).get
    check fastest[0].text == "efforts 1: 1 gold"
    let ps = blockOf(fastest)
    check ps[1].headings.mapIt(it.text) ==
      @[
        "climb", "cat", "length/km", "gain/m", "gradient/%", "time", "all time", "then",
        "12 months",
      ]
    let row = ps[1].rows[0]
    check row.mapIt(it.text) ==
      @["Cuesta", "3", "1.5", "+120", "8.0", "1m20s", "1/3", "1/3", "1/3"]
    check row[6].styles == @["gold"] and row[8].styles == @["gold"]
    let slowest = blockOf(s.drawn(rides[0]).get)[1].rows[0]
    check slowest.mapIt(it.text)[6 .. 8] == @["3/3", "1/1", "3/3"]
    check slowest[6].styles == @["bronze"] and slowest[7].styles.len == 0
      # (alone then: no medal)
    check s.drawn(rides[0]).get[0].text == "efforts 1: 1 bronze"
    let compact = s.forms(rides[2])
    check compact.len == 2
    let pieces = blockOf(compact[1])
    check pieces[0].line.text == "efforts 1: 1 gold" and pieces[1].kind == bkTable and
      pieces[1].compact and pieces[1].headings.len == 0
    check pieces[1].rows[0].mapIt(it.text) ==
      @["Cuesta", "3", "1.5km", "+120m", "8.0%", "1m20s", "1/3", "1/3", "1/3"]
    check pieces[1].rows[0][6].styles == @["gold"]
  test "a retired segment is not shown; a ride with no efforts has no section":
    let s = fresh("retired")
    defer:
      s.close()
    fill(s, "a")
    let ride = s.db.scalar(ActivityId, "select id from activity")
    check s.drawn(ride).isNone
    s.db.execute("insert into segment(length_m, retired) values (1500, 1)")
    s.db.climbOfLast(120.0, 8.0)
    s.db.execute(
      """insert into effort(segment_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
         values (1, :ride, 1000, 1100, 100, 0)""",
      ride = ride,
    )
    check s.drawn(ride).isNone

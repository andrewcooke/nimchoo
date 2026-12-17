import std/[options, os, sequtils, times, unittest]
import nimchoo/core/[extension, ids, line, tabular]
import nimchoo/pkg/library/ui/window
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[climbrows, pieces, userdata]

let dir = getTempDir() / "nch-test-sectors-section"

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

let section = extensions.get(summarySectionPoint).filterIt(
  it.subject == "activities" and it.name == "efforts"
)[0]

proc drawn(s: Session, ride: ActivityId): Option[seq[Line]] =
  ## The block, if there is one.
  let lines = section.read(s, extensions, int64(ride)).linesIn
  if lines.len > 0:
    some(lines)
  else:
    none(seq[Line])

proc styles(l: Line): seq[string] =
  for sp in l:
    for st in sp.styles:
      result.add $st

suite "sectors: the efforts of a ride in the summary":
  test "each effort under its kind's headings, with its time, its places and their medals":
    let s = fresh("section")
    defer:
      s.close()
    for tag in ["a", "b", "c"]:
      fill(s, tag)
    let rides = s.db.query(ActivityId, "select id from activity order by id")
    s.db.execute("insert into sector(length_m, name) values (1500, 'Cuesta')")
    s.db.climbOfLast(120.0, 8.0, some("3"))
    let recent = getTime().toUnixFloat - 30 * 86400.0
    for k, elapsed in [100.0, 90.0, 80.0]:
      s.db.execute(
        """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
           values (1, :ride, :start, :finish, :elapsed, 0)""",
        ride = rides[k],
        start = recent + float(k) * 86400,
        finish = recent + float(k) * 86400 + elapsed,
        elapsed = elapsed,
      )
    let fastest = s.drawn(rides[2]).get
    check fastest[0].text == "efforts 1: 1 gold"
    let ps = blockOf(fastest)
    check cellsOf(ps[1].lines).headings.mapIt(it.text) ==
      @[
        "climb", "cat", "length", "gain", "gradient", "time", "..all", "..12m", "all",
        "12m",
      ]
    let row = cellsOf(ps[1].lines).rows[0]
    check row.mapIt(it.text) ==
      @["Cuesta", "3", "1.5km", "+120m", "8.0%", "1m20s", "1/3", "1/3", "1/3", "1/3"]
    check row[6].styles == @["gold"] and row[9].styles == @["gold"]
    let slowest = cellsOf(blockOf(s.drawn(rides[0]).get)[1].lines).rows[0]
    check slowest.mapIt(it.text)[6 .. 9] == @["1/1", "1/1", "3/3", "3/3"]
    check slowest[8].styles == @["bronze"] and slowest[6].styles.len == 0
      # (alone then: no medal)
    check s.drawn(rides[0]).get[0].text == "efforts 1: 1 bronze"
    let things = section.read(s, extensions, int64(rides[2]))[1].things
    check things == some(Things(subject: "climbs", column: 0, ids: @[1'i64]))
      # (the window opens the climb from its name)
    let sorts = section.read(s, extensions, int64(rides[2]))[1].sorts
    check sorts.mapIt(it.heading.column) ==
      @[0, 2, 3, 4, 5]
        # (the name, length, gain and gradient, by the kind's keys; the time; not `cat`, not the places)
    check sorts.mapIt(it.heading.key) ==
      @[some("name"), some("length"), some("gain"), some("gradient"), none(string)]
    check sorts[4].better == @[0] and sorts[4].ranked
  test "a retired sector is not shown; a ride with no efforts has no section":
    let s = fresh("retired")
    defer:
      s.close()
    fill(s, "a")
    let ride = s.db.scalar(ActivityId, "select id from activity")
    check s.drawn(ride).isNone
    s.db.execute("insert into sector(length_m, retired) values (1500, 1)")
    s.db.climbOfLast(120.0, 8.0)
    s.db.execute(
      """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
         values (1, :ride, 1000, 1100, 100, 0)""",
      ride = ride,
    )
    check s.drawn(ride).isNone

import std/[options, os, sequtils, times, unittest]
import nimchoo/core/[extension, ids, line, tabular]
import nimchoo/pkg/library/ui/laidout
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
    s.db.climbOfLast(120.0, 8.0)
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
    check fastest[0].text == "efforts: 1 (1 gold)"
    let ps = section.read(s, extensions, int64(rides[2]))
    check ps[1].grid.headings.mapIt(it.text) ==
      @[
        "climb", "length", "gain", "gradient", "efforts", "time", "..all", "..12m",
        "all", "12m",
      ]
    let row = ps[1].grid.rows[0].cells
    check row.mapIt(it.text) ==
      @[
        "Cuesta", "1.5km", "+120m·4C", "8.0%", "3", "1m20s@67.5kmh", "1/3", "1/3",
        "1/3", "1/3",
      ]
    check row[6].styles == @["gold"] and row[9].styles == @["gold"]
    let slowest = section.read(s, extensions, int64(rides[0]))[1].grid.rows[0].cells
    check slowest.mapIt(it.text)[6 .. 9] == @["1/1", "1/1", "3/3", "3/3"]
    check slowest[8].styles == @["bronze"] and slowest[6].styles.len == 0
      # (alone then: no medal)
    check s.drawn(rides[0]).get[0].text == "efforts: 1 (1 bronze)"
    check ps[1].things == some(Things(subject: "climbs", column: 0))
    check ps[1].grid.rows.mapIt(it.id) ==
      @[some(1'i64)] # (the window opens the climb from its name)
    let sorts = section.read(s, extensions, int64(rides[2]))[1].sorts
    check sorts.mapIt(it.heading.column) ==
      @[0, 1, 2, 3, 4]
        # (the name, length, gain, gradient and efforts, by the kind's keys; not the time nor the places, which
        # compare efforts on different climbs)
    check sorts.mapIt(it.heading.key) ==
      @["name", "length", "gain", "gradient", "efforts"].mapIt(some(it))
  test "each row says when it was ridden, from its start to its finish, for the ride's profile":
    let s = fresh("marks")
    defer:
      s.close()
    fill(s, "a")
    let ride = s.db.scalar(ActivityId, "select id from activity")
    for k in 1 .. 3:
      let (gain, start) = (10.0 * float(k), 1000.0 * float(k))
      s.db.execute("insert into sector(length_m, name) values (1500, 'Cuesta')")
      s.db.climbOfLast(gain, 8.0)
      s.db.execute(
        """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
           values ((select max(id) from sector), :ride, :start, :start + 100, 100, 0)""",
        ride = ride,
        start = start,
      )
    let table = section.read(s, extensions, int64(ride))[1]
    check table.grid.rows.mapIt(it.cells[2].text) ==
      @["+30m", "+20m", "+10m"] # (the biggest climb first)
    check table.about == @[3000.0, 2000.0, 1000.0].mapIt(some(stretch(1, it, it + 100)))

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

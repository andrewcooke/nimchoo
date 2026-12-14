import std/[options, os, sequtils, times, unittest]
import nimchoo/core/[extension, ids, line, tabular]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/altitude/stored
import nimchoo/pkg/activity/bests/[targets, work]
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[arrays, userdata]

let dir = getTempDir() / "nch-test-bests"

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

proc ride(
    s: Session, tag: string, start: int64, mps: float, seconds = 2000
): ActivityId =
  ## A ride (`fill`: a position and the height of the ground under it) whose distance grows `mps` a second.
  fill(s, tag)
  let id = s.db.scalar(ActivityId, "select max(id) from activity")
  s.db.execute(
    "update activity_all set start_epoch = :start where id = :id",
    start = start,
    id = id,
  )
  var rows: seq[(UnixTime, float)]
  for t in 0 .. seconds:
    rows.add (UnixTime(start + t), mps * float(t))
  s.db.putSeries(int64(id), rdDistance, rows)
  id

suite "bests: kept":
  test "each ride once, a row for each target it reaches; a ride without the heights of the ground waits":
    let s = fresh("kept")
    defer:
      s.close()
    let a = s.ride("a", 1_000_000, 10.0) # 20 km: 10 km only
    let b = s.ride("b", 2_000_000, 15.0) # 30 km: 10 km and 25 km
    s.db.execute("delete from terrain where activity_id = :id", id = b)
    var seen: seq[(int, int)]
    let progress = proc(done, total: int) {.closure, raises: [].} =
      seen.add (done, total)
    let done = ensureBests(s, progress)
    check done == Done(rides: 1, waiting: 1) and seen == @[(1, 1)]
    check s.db.query(
      (Target, float, float),
      "select target, elapsed_s, start_m from best where activity_id = :id",
      id = a,
    ) == @[(tg10km, 1000.0, 0.0)]
    check ensureBests(s) == Done(rides: 0, waiting: 1) # (looked at once)
    writeHeights(s.db, b, UnixTime(5), [(UnixTime(5), 100.0)])
    check ensureBests(s) == Done(rides: 1, waiting: 0)
    check s.db.query(
      Target, "select target from best where activity_id = :id order by target", id = b
    ) == @[tg10km, tg25km]

suite "bests: the summary":
  let section = extensions.get(summarySectionPoint).filterIt(it.name == "bests")[0]

  test "a row for each target reached: its time, where it began and its places, with medals":
    let s = fresh("section")
    defer:
      s.close()
    let recent = getTime().toUnix - 30 * 86400
    var rides: seq[ActivityId]
    for k, mps in [10.0, 12.0, 8.0]:
      rides.add s.ride($k, recent + k * 86400, mps)
    discard ensureBests(s)
    let lines = section.read(s, extensions, int64(rides[1]))
    check lines[0].text == "bests 1: 1 gold"
    let cells = cellsOf(blockOf(lines)[1].lines)
    check cells.headings.mapIt(it.text) ==
      @["target", "time", "offset", "all", "12m", "..all", "..12m"]
    check cells.rows[0].mapIt(it.text) ==
      @["10km", "13m53s", "0.0km@0s", "1/3", "1/3", "1/2", "1/2"]
    check section.read(s, extensions, int64(rides[2]))[0].text == "bests 1: 1 bronze"

  test "a ride that reached no target has no section":
    let s = fresh("none")
    defer:
      s.close()
    let r = s.ride("a", 1_000_000, 1.0)
    discard ensureBests(s)
    check section.read(s, extensions, int64(r)).len == 0

  test "the rows are in the order of the targets, the distances first":
    let s = fresh("order")
    defer:
      s.close()
    let r = s.ride("a", 1_000_000, 1.0)
    for (target, elapsed) in [(tgUp500m, 3000.0), (tg25km, 4000.0), (tg10km, 1500.0)]:
      s.db.execute(
        "insert into best(activity_id, target, start_epoch, elapsed_s) values (:r, :target, 1000000, :elapsed)",
        r = r,
        target = int64(ord(target)),
        elapsed = elapsed,
      )
    let rows = cellsOf(blockOf(section.read(s, extensions, int64(r)))[1].lines).rows
    check rows.mapIt(it[0].text) == @["10km", "25km", "+500m"]
    check rows[0][2].text == "-@0s" # (no distance where it began)

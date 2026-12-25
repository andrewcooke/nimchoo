import std/[options, sequtils, times, unittest]
import nimchoo/core/[extension, ids, line, tabular]
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/bests/[targets, work]
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import extensions
import ../../support/[bestsdata, pieces]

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
    let ps = section.read(s, extensions, int64(rides[1]))
    check ps.linesIn[0].text == "bests 1: 1 gold"
    let cells = ps[1].grid
    check cells.headings.mapIt(it.text) ==
      @["target", "time", "offset", "..all", "..12m", "all", "12m"]
    check cells.rows[0].cells.mapIt(it.text) ==
      @["10km", "13m53s", "0.0km@0s", "1/2", "1/2", "1/3", "1/3"]
    check section.read(s, extensions, int64(rides[2])).linesIn[0].text ==
      "bests 1: 1 bronze"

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
    for (target, elapsed) in [(tgCat3, 3000.0), (tg25km, 4000.0), (tg10km, 1500.0)]:
      s.db.execute(
        "insert into best(activity_id, target, start_epoch, elapsed_s) values (:r, :target, 1000000, :elapsed)",
        r = r,
        target = int64(ord(target)),
        elapsed = elapsed,
      )
    let table = section.read(s, extensions, int64(r))[1]
    let rows = table.grid.rows.mapIt(it.cells)
    check table.extents ==
      @[1500.0, 4000.0, 3000.0].mapIt(
        some(Extent(start: 1_000_000, finish: 1_000_000 + it))
      ) # (when each was ridden, for the profile)
    check rows.mapIt(it[0].text) == @["10km", "25km", "+160m (3)"]
    check rows[0][2].text == "-@0s" # (no distance where it began)

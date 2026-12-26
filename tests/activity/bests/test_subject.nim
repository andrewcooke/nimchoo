## The targets as a subject (bests/subject.nim), and the page of each (bests/ridesection.nim).

import std/[options, sequtils, strutils, times, unittest]
import nimchoo/core/[extension, ids, line, tabular]
import nimchoo/pkg/library/ui/[laidout, vocabulary]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/selection/selection
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/[sort, subjects]
import nimchoo/pkg/activity/bests/[subject, targets, work]
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import extensions
import ../../support/[bestsdata, pieces]

let picking = extensions.get(subjectPoint).filterIt(it.name == bestsName)[0].pick.get
let page = extensions.get(summarySectionPoint).filterIt(it.subject == bestsName)[0]

proc world(name: string): (Session, seq[ActivityId]) =
  ## Three rides with a best over 10km (at 10, 12 and 8 m/s), the last with one of 3cat too, the first selected.
  let s = fresh(name)
  let recent = getTime().toUnix - 30 * 86400
  var rides: seq[ActivityId]
  for k, mps in [10.0, 12.0, 8.0]:
    rides.add s.ride($k, recent + k * 86400, mps)
  discard ensureBests(s)
  s.db.execute(
    "insert into best(activity_id, target, start_epoch, elapsed_s) values (:r, :target, :at, 3000)",
    r = rides[2],
    target = tgCat3,
    at = float(recent + 2 * 86400),
  )
  s.replaceSelection(rides[0 .. 0])
  (s, rides)

suite "bests: the targets as a subject":
  test "those that a ride reached, in their order, each with its best time and how many rides; those of the selected rides":
    let (s, _) = world("subject")
    defer:
      s.close()
    let all = picking.all(s, none(Sorting))
    check all.mapIt(it.label) ==
      @["10km (13m53s@43.2kmh, 3 rides)", "+160m·3cat (50m00s, 1 ride)"]
    check all.allIt(it.start.isNone)
    check picking.selection(s, none(Sorting)).mapIt(it.id) == @[tg10km.thingId]

  test "another user's rides are not among them":
    let (s, _) = world("others")
    defer:
      s.close()
    s.db.execute("insert into user(name, is_default) values ('other', 0)")
    s.db.execute("update file set user_id = (select id from user where name = 'other')")
    check picking.all(s, none(Sorting)).len == 0
    check page.read(s, extensions, tg10km.thingId).len == 0

  test "its page: the rides that reached it, the fastest first, with their speed and places; each about its part of the ride":
    let (s, rides) = world("page")
    defer:
      s.close()
    let ps = page.read(s, extensions, tg10km.thingId)
    check ps.linesIn[0].text.startsWith("rides: 3 (")
    let table = ps[1].grid
    check table.headings.mapIt(it.text) ==
      @["time", "..all", "..12m", "all", "12m", "ride"]
    check table.rows.mapIt(it.cells[0].text) ==
      @["13m53s@43.2kmh", "16m40s@36.0kmh", "20m50s@28.8kmh"]
    check table.rows.mapIt(it.cells[3].text) == @["1/3", "2/3", "3/3"]
    check table.rows.mapIt(it.id.get) == @[rides[1], rides[0], rides[2]].mapIt(
      int64(it)
    )
    check table.rows.mapIt(selectedStyle in it.styles) == @[false, true, false]
    check ps[1].things.get.subject == "activities" and ps[1].about.allIt(it.isSome)
    check page.read(s, extensions, tgCat3.thingId)[1].grid.rows[0].cells[0].text ==
      "50m00s" # (no speed up a climb: how long it was is not known)

  test "the targets of a ride open their pages, among them all":
    let (s, rides) = world("jump")
    defer:
      s.close()
    let section = extensions.get(summarySectionPoint).filterIt(it.name == "bests")[0]
    let table = section.read(s, extensions, int64(rides[2]))[1]
    check table.things == some(Things(subject: bestsName, column: 0, all: true))
    check table.grid.rows.mapIt(it.id.get) == @[tg10km.thingId, tgCat3.thingId]

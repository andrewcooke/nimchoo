import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[extension, line, tabular]
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/values
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import extensions
import ../../support/[climbdata, shims]

let section = extensions.get(summarySectionPoint).filterIt(it.name == "ride")[0]

suite "activities: the ride in the summary":
  test "the totals of its distance, elapsed time and ascent up to it, and their places, each the more the better, among the rider's":
    let s = fresh("ride-places")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0)) # (climbs 120 m)
    s.addRide("default", "b", 90000, 5.0, eastbound(5.0, to0 = 500.0))
      # (shorter, flat; as long in time: a tie)
    s.db.execute("update activity_all set distance_m = 7000 where id = 1")
    s.db.execute("update activity_all set distance_m = 1000 where id = 2")
    let tables = section.read(s, extensions, 2).filterIt(it.kind == bkTable)
    check tables.len == 1
    let cells = tables[0].grid
    check cells.headings.mapIt(it.text) ==
      @["", "..all", "..12m", "all", "12m", "..all", "..12m"]
        # (the value, the ride's places, then the rider's totals up to the ride)
    check cells.rows.mapIt(it.cells.mapIt(it.text)) ==
      @[
        @["distance", "2/2", "2/2", "2/2", "-", "8.0km", "8.0km"],
        @["elapsed", "1/2", "1/2", "1/2", "-", "5h33m", "5h33m"],
        @["ascent", "2/2", "2/2", "2/2", "-", "+120m", "+120m"],
      ]
  test "the values in a ride, in the order of the registry: of the activities, of the whole ride, needing no task":
    let inRide = extensions.get(valuePoint).filterIt(it.inRide)
    check inRide.mapIt(it.name) == @["distance", "elapsed", "ascent"]
    check inRide.allIt(it.subject == "activities" and it.item.isNone)
    check inRide.allIt(it.needs.len == 0)
      # (the section's tasks are its own, fixed: a value that needs one would be read before its work is done)

  test "each tag opens its page, among all the tags":
    let s = fresh("ride-tags")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0))
    s.addRide("default", "b", 90000, 5.0, eastbound(5.0))
    for (a, t) in [(1'i64, "bike:cotic"), (2, "bike:Cotic"), (2, "wet")]:
      s.db.addTag(a, t)
    let tags = section.read(s, extensions, 2).filterIt(
        it.kind == bkHeadline and it.name == "tags"
      )
    check tags.len == 1
    let items = tags[0].details
    check items.mapIt(it.line.text) == @["bike:cotic", "wet"]
    let cotic = items[0].jump.get
    check cotic ==
      Jump(
        thing: Thing(
          subject: "tags",
          id: s.db.scalar(int64, "select id from tag where name = 'bike:cotic'"),
        ),
        all: true,
      )
    check items[1].jump.get.thing.id != cotic.thing.id

suite "activities: the rides with a tag in its summary":
  let tagSection = extensions.get(summarySectionPoint).filterIt(
    it.subject == "tags" and it.name == "rides"
  )[0]
  test "how many, how far and how long, then each ride, the newest first, which the window opens":
    let s = fresh("tag-rides")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0))
    s.addRide("default", "b", 90000, 5.0, eastbound(5.0))
    s.addRide("default", "c", 180000, 5.0, eastbound(5.0))
    s.db.execute("update activity_all set distance_m = 7000 where id = 1")
    s.db.execute("update activity_all set distance_m = 1000 where id = 2")
    for a in [1'i64, 2]:
      s.db.addTag(a, "bike:cotic")
    let tag = s.db.scalar(int64, "select id from tag")
    let pieces = tagSection.read(s, extensions, tag)
    check pieces.len == 2
    check pieces[0].lineOf.text.startsWith("rides 2: 8.0km, ")
    let table = pieces[1]
    check table.grid.headings.mapIt(it.text) == @["ride", "distance", "active"]
    check table.grid.rows.mapIt(it.id.get) == @[2'i64, 1] # (the newest first; not c)
    check table.grid.rows.mapIt(it.cells[1].text) == @["1.0km", "7.0km"]
    check table.things.get == Things(subject: "activities", column: 0)
    check tagSection.read(s, extensions, tag + 1).len == 0 # (no such tag: nothing)

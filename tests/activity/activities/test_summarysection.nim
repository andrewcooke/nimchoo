import std/[algorithm, options, sequtils, unittest]
import nimchoo/core/[extension, line, tabular]
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/values
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import extensions
import ../../support/climbdata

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

  test "each tag opens this ride among the rides with it, as `--tags TAG` says":
    let s = fresh("ride-tags")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0))
    s.addRide("default", "b", 90000, 5.0, eastbound(5.0))
    s.db.execute(
      "insert into activity_tag(activity_id, tag, folded) values (1, 'bike:cotic', 'bike:cotic'), (2, 'bike:Cotic', 'bike:cotic'), (2, 'wet', 'wet')"
    )
    let tags = section.read(s, extensions, 2).filterIt(
        it.kind == bkHeadline and it.name == "tags"
      )
    check tags.len == 1
    let items = tags[0].details
    check items.mapIt(it.line.text) == @["bike:Cotic", "wet"]
    let cotic = items[0].jump.get
    check cotic.thing == Thing(subject: "activities", id: 2)
    check cotic.among.kind == amListed and cotic.among.said == "--tags bike:Cotic"
    check cotic.among.ids.sorted == @[1'i64, 2] # (by the folded form: both)
    check items[1].jump.get.among.ids == @[2'i64]

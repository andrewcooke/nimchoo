import std/[sequtils, unittest]
import nimchoo/core/[extension, line, tabular]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import extensions
import ../../support/climbdata

let section = extensions.get(summarySectionPoint).filterIt(it.name == "ride")[0]

suite "activities: the ride in the summary":
  test "the places of its distance, elapsed time and ascent, each the more the better, among the rider's":
    let s = fresh("ride-places")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0)) # (climbs 120 m)
    s.addRide("default", "b", 90000, 5.0, eastbound(5.0, to0 = 500.0))
      # (shorter, flat; as long in time: a tie)
    s.db.execute("update activity_all set distance_m = 7000 where id = 1")
    s.db.execute("update activity_all set distance_m = 1000 where id = 2")
    let tables = blockOf(section.read(s, extensions, 2)).filterIt(it.kind == bkTable)
    let cells = cellsOf(tables[0].lines)
    check cells.headings.mapIt(it.text) == @["", "all", "12m", "..all", "..12m"]
    check cells.rows.mapIt(it.mapIt(it.text)) ==
      @[
        @["distance", "2/2", "-", "2/2", "2/2"],
        @["elapsed", "1/2", "-", "1/2", "1/2"],
        @["ascent", "2/2", "-", "2/2", "2/2"],
      ]
    let totals = cellsOf(tables[1].lines)
    check totals.headings.mapIt(it.text) == @["total", "..all", "..12m"]
    check totals.rows.mapIt(it.mapIt(it.text)) ==
      @[
        @["distance", "8.0km", "8.0km"],
        @["elapsed", "5h33m", "5h33m"],
        @["ascent", "+120m", "+120m"],
      ]

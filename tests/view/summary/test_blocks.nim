import std/[options, unittest]
import nimchoo/core/[line, tabular]
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/view/summary/blocks

suite "summary: a section's block":
  test "a table of things has its thing in each row, which goes with the row":
    let climbs = some(Things(subject: "climbs", column: 0))
    let g = grid(@["climb"], @[row(@[plain("Farellones")], id = some(7'i64))])
    check piece(g, climbs).grid.rows[0].id == some(7'i64)
    expect AssertionDefect:
      discard piece(grid(@["climb"], @[row(@["El Toyo"])]), climbs)
    check piece(grid(@["climb"], @[row(@["El Toyo"])])).things.isNone
      # (a table of no things needs no ids)

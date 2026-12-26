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
  test "a headline is written one way: its name and a colon, then the values that say something, a space between":
    let zones =
      headline("zones", plain("122bpm"), newSeq[Span](), note(plain("missing 5m00s")))
    check zones.lineOf.markupOf == "<em zones>: 122bpm <hide (>missing 5m00s<hide )>"
    check zones.items.len == 1 # (one place of the cursor)
    let tags = headline("tags", @[Item(line: plain("a")), Item(line: plain("b"))])
    check tags.lineOf.text == "tags: a b" and tags.items.len == 2
    check headline("zones", newSeq[Span]()).lineOf.text == "zones:"

  test "a headline's values are given apart, not joined with a comma":
    expect AssertionDefect:
      discard headline("ff", plain("impulse 267, fitness 2,210"))
    check headline("ff", plain("impulse 267"), plain("fitness 2,210")).lineOf.text ==
      "ff: impulse 267 fitness 2,210"
    check headline("efforts", plain("6"), note(plain("1 climb, 5 segments"))).lineOf.text ==
      "efforts: 6 (1 climb, 5 segments)"

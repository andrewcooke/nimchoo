import std/[sequtils, unittest]
import nimchoo/core/[line, markup]
import nimchoo/packages/summary/blocks

func ranks(ps: seq[Piece]): seq[int] =
  for p in ps:
    result.add p.unitRanks

func texts(ls: seq[Line]): seq[string] =
  ls.mapIt(it.text)

suite "summary: a section's block":
  test "a line ranks by its styles: em first, plain, then hide (em wins over hide)":
    let ps =
      blockOf(@[~"<em ride> 1h", ~"from 10:24", ~"<hide aside>", ~"<em a> <hide b>"])
    check ps.ranks == @[1, 2, 4, 1]
    check ps.allIt(it.kind == bkLine)
  test "blank lines: none in a style is spare; <em >, <tr > and <hide > keep their rank":
    let ps = blockOf(@[plain(""), ~"<em >", ~"<tr >", ~"<hide >", newSeq[Span]()])
    check ps.ranks == @[spare, 1, 3, 4, spare]
    check ps.allIt(it.kind == bkBlank)
  test "th and tr side by side are one table, read into cells, each row ranked by whether it is selected; a th starts another":
    let ps = blockOf(
      @[
        ~"<th climb | gain/m>",
        ~"<tr Farellones | <em +1211>>",
        ~"<select <tr El Toyo | +245>>",
        ~"<th x>",
        ~"<tr 1>",
      ]
    )
    check ps.len == 2 and
      ps.ranks ==
      @[otherRank, selectedRank, otherRank]
        # (each row: the selected one with the tables' rank, the others after the asides)
    check ps[0].headings.texts == @["climb", "gain/m"]
    check ps[0].rows.mapIt(it.texts) == @[
      @["Farellones", "+1211"], @["El Toyo", "+245"]
    ]
    check ps[0].rows[0][1] == ~"<em +1211>" # (the styles inside a cell are kept)
    check ps[0].rowStyles.mapIt(it.mapIt($it)) == @[newSeq[string](), @["select"]]
    check ps[1].headings.texts == @["x"] and ps[1].rows.len == 1
  test "a tr with no th above it is a table without headings; a line between ends a table":
    let ps = blockOf(@[~"<tr a | 1>", plain("note"), ~"<tr b | 2>"])
    check ps.mapIt(it.kind) == @[bkTable, bkLine, bkTable]
    check ps[0].headings.len == 0 and ps[2].rows.mapIt(it.texts) == @[@["b", "2"]]
  test "tc lines side by side are a compact table, without headings; a tr after them starts another":
    let ps = blockOf(@[~"<tc a | 1>", ~"<select <tc b | 2>>", ~"<tr c | 3>"])
    check ps.mapIt(it.kind) == @[bkTable, bkTable]
    check ps[0].compact and ps[0].headings.len == 0 and
      ps[0].rows.mapIt(it.texts) == @[@["a", "1"], @["b", "2"]]
    check ps[0].unitRanks == @[otherRank, selectedRank]
    check not ps[1].compact
    check blockOf(@[rowLine(@[plain("x"), plain("y")], compact = true)])[0].compact
  test "text beside a table's row on its line is a bug, not dropped":
    expect AssertionDefect:
      discard blockOf(@[~"<tr a | b> trailing"])
    expect AssertionDefect:
      discard blockOf(@[~"leading <tc a | b>"])
  test "headings and rows made from lists read back as written":
    let ps = blockOf(
      @[headingsLine(@["a", "b"]), rowLine(@[plain("x|y"), ~"<em 2>"], selected = true)]
    )
    check ps[0].headings.texts == @["a", "b"]
    check ps[0].rows[0].texts == @["x|y", "2"] # (a bar in a value is text)
    check ps[0].rowStyles.mapIt(it.mapIt($it)) == @[@["select"]]

suite "summary: columns of numbers":
  test "numbers as the program writes them: signs, commas, decimals, durations, counts":
    for t in [
      "5.5", "+1,211", "-3", "1,234.5", "4h41m", "22m00s", "90s", "1:02:03", "47:28",
      "42 of 43", "2/107",
    ]:
      check t.isNumber
    for t in [
      "", "HC", "5.5km", "7.4%", "1.", ".5", ",5", "Farellones", "33:28 2021-02-25",
      "a of b",
    ]:
      check not t.isNumber
  test "in a compact table a number may carry its unit, and is still right-aligned":
    let rows = @[@["14.5km", "+1052m", "7.2%", "HC"], @["5.9km", "+409m", "6.9%", "2"]].mapIt(
      it.mapIt(plain(it))
    )
    check numberColumns(rows, withUnits = true) == {0, 1, 2}
    check numberColumns(rows) == {}
  test "a column is right-aligned when its cells are all numbers (empty cells and dashes aside)":
    let rows = @[
      @[plain("a"), plain("5.5"), plain("-"), plain(""), plain("HC")],
      @[plain("b"), plain("12.0"), plain("3"), plain(""), plain("4")],
    ]
    check numberColumns(rows) == {1, 2}
    check numberColumns(@[]) == {}

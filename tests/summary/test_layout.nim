import std/[sequtils, strutils, unicode, unittest]
import nimchoo/core/[line, markup]
import nimchoo/packages/summary/[blocks, layout, sections]

func shown(name: string, lines: seq[Line]): Shown =
  Shown(name: name, pieces: blockOf(lines))

func texts(ls: seq[Line]): seq[string] =
  ls.mapIt(it.text)

let title = plain("title")
let wide = room(80)
  # (a page widens a table to the room: the tests of placing give a room as wide as the table, and one test widens)

func table(prefix: string, n: int): seq[Line] =
  ## A table of `n` rows ("p1" ...), with headings.
  result.add ~"<th name | n>"
  for k in 1 .. n:
    result.add ~"<tr {prefix}{k} | {k}>"

suite "summary: fitting the window":
  test "with room, everything, in order, a blank line before each section, the first too":
    let ss = @[shown("a", @[~"<em a>", plain("a text")]), shown("b", @[~"<em b>"])]
    check page(title, ss, wide, 20).texts == @["title", "", "a", "a text", "", "b"]
  test "headlines first, round the sections, then plain text, then asides, then a table with nothing selected":
    let ss = @[
      shown("a", @[~"<em a1>", plain("a2"), ~"<hide a4>"]),
      shown("b", @[~"<em b1>", plain("b2")] & table("r", 2)),
    ]
    check page(title, ss, wide, 3).texts == @["title", "a1", "b1"]
    check page(title, ss, wide, 5).texts == @["title", "a1", "a2", "b1", "b2"]
    check page(title, ss, wide, 8).texts == @["title", "a1", "a2", "a4", "b1", "b2"]
    # a table's headings come with its first row (the rule under them too)
    check page(title, ss, room(8), 9).texts ==
      @[
        "title", "a1", "a2", "a4", "b1", "b2", "name │ n", "─────┼──",
        "r1   │ 1",
      ]
    check page(title, ss, room(8), 10).texts ==
      @[
        "title", "a1", "a2", "a4", "b1", "b2", "name │ n", "─────┼──",
        "r1   │ 1", "r2   │ 2",
      ]
  test "the selected rows of a table come before the asides, the others after; drawn in the order written, as wide as all":
    let ss = @[
      shown(
        "a",
        @[
          ~"<em a>",
          ~"<th name | n>",
          ~"<tr r1 | 1>",
          ~"<select <tr r2 | 2>>",
          ~"<tr longer | 3>",
          ~"<hide aside>",
        ],
      )
    ]
    check page(title, ss, room(10), 5).texts ==
      @["title", "a", "name   │ n", "───────┼──", "r2     │ 2"]
    check page(title, ss, room(10), 6).texts ==
      @[
        "title", "a", "name   │ n", "───────┼──", "r2     │ 2",
        "aside",
      ]
    check page(title, ss, room(10), 7).texts ==
      @[
        "title", "a", "name   │ n", "───────┼──", "r1     │ 1",
        "r2     │ 2", "aside",
      ]
    check page(title, ss, room(10), 8).texts ==
      @[
        "title", "a", "name   │ n", "───────┼──", "r1     │ 1",
        "r2     │ 2", "longer │ 3", "aside",
      ]
  test "round-robin: many headlines in one section do not keep another out":
    let ss =
      @[shown("a", @[~"<em a1>", ~"<em a2>", ~"<em a3>"]), shown("b", @[~"<em b1>"])]
    check page(title, ss, wide, 3).texts == @["title", "a1", "b1"]
  test "a table's rows give way from the bottom, and its headings never show alone":
    let ss = @[shown("a", table("r", 5))]
    check page(title, ss, room(8), 5).texts ==
      @["title", "name │ n", "─────┼──", "r1   │ 1", "r2   │ 2"]
    check page(title, @[shown("a", table("r", 5)), shown("b", @[~"<em b>"])], wide, 3).texts ==
      @["title", "b", "... a"]
  test "a line that does not fit is passed over, and the section keeps its turn":
    let ss = @[shown("a", table("r", 1) & @[plain("a2")])]
    check page(title, ss, wide, 2).texts == @["title", "a2"]
  test "blank lines only when everything else is shown; side by side they are one":
    let ss = @[
      shown("a", @[~"<em a>", plain(""), plain(""), plain("a2")]),
      shown("b", @[~"<em b>"]),
    ]
    check page(title, ss, wide, 10).texts == @["title", "", "a", "", "a2", "", "b"]
    check page(title, ss, wide, 4).texts == @["title", "a", "a2", "b"]
  test "a blank line in a style is placed with its rank":
    let ss = @[shown("a", @[~"<em a>", ~"<em >", plain("a2"), plain("")])]
    check page(title, ss, wide, 4).texts == @["title", "a", "", "a2"]
    check page(title, ss, wide, 3).texts ==
      @["title", "a"]
        # (the blank is placed first, with its rank, and then a2 has no room; a page does not end in a blank)
  test "the sections left out are named on the last line, in bad, and room is kept for it":
    let ss = @[
      shown("a", @[~"<em a1>", ~"<em a2>"]),
      shown("b", table("r", 1)),
      shown("c", table("s", 1)),
    ]
    let p = page(title, ss, wide, 4)
    check p.texts == @["title", "a1", "a2", "... b, c"]
    check $p[^1][0].styles[0] == "bad"
  test "every line is cut to the width":
    check page(
      plain("a long title"), @[shown("x", @[plain("0123456789")])], room(6), 10
    ).texts == @["a lon…", "", "01234…"]
  test "a column of numbers is aligned to the right":
    let ss = @[shown("a", @[~"<th name | km>", ~"<tr a | 5.5>", ~"<tr b | 12.0>"])]
    check page(title, ss, room(11), 10).texts[^2 .. ^1] ==
      @["a    │  5.5", "b    │ 12.0"]
  test "a table is widened to the room on a page, not in full":
    let ss = @[shown("a", table("r", 1))]
    check page(title, ss, room(12), 10).texts[^1] == "r1     │   1"
    check full(title, ss, room(12)).texts[^1] == "r1   │ 1"
  test "full: everything, nothing cut":
    let ss =
      @[shown("a", @[~"<em a>", plain("0123456789")]), shown("b", @[~"<hide b>"])]
    check full(title, ss, room(6)).texts == @["title", "", "a", "0123456789", "", "b"]

suite "summary: a section's forms":
  let wideForm = @[~"<em efforts>", ~"<th name | gain/m>", ~"<tr Farellones | +1052>"]
  let compactForm = @[~"<em efforts>", ~"<tc Farellones | +1052m>"]

  test "a compact table: no headings, a space between its columns, lined up, numbers with units to the right":
    let ps = blockOf(@[~"<tc a | 1.5km | 1>", ~"<tc bbb | 14.5km | 22>"])
    check page(title, @[Shown(name: "x", pieces: ps)], room(13), 10).texts ==
      @["title", "", "a    1.5km  1", "bbb 14.5km 22"]

  test "how wide a block is when nothing is cut or wrapped":
    check naturalWidth(blockOf(wideForm), false) == "Farellones │ gain/m".runeLen
    check naturalWidth(blockOf(compactForm), false) == "Farellones +1052m".len
    check naturalWidth(blockOf(@[plain("x".repeat(200))]), false) == 200

  test "the first form that fits the width is shown, the next made only if it does not":
    var made: seq[int]
    let forms = @[
      Form(
        proc(): seq[Line] =
          made.add 0
          wideForm
      ),
      Form(
        proc(): seq[Line] =
          made.add 1
          compactForm
      ),
    ]
    check chosen(forms, room(80))[1].compact == false and made == @[0]
    made = @[]
    check chosen(forms, room(17))[1].compact and made == @[0, 1]
    made = @[]
    check chosen(forms, room(5))[1].compact and
      made == @[0, 1] # (none fits: the last, to be cut)

import std/[options, sequtils, strutils, tables, unittest]
import nimchoo/core/[line, markup]
import nimchoo/pkg/library/ui/window
import nimchoo/pkg/view/summary/[blocks, layout]
import ../../support/[laid, rooms]

func shown(name: string, lines: seq[Line]): Shown =
  Shown(name: name, pieces: blockOf(lines))

func texts(ls: seq[Line]): seq[string] =
  ls.mapIt(it.text)

let title = plain("title")

func document(title: Line, sections: seq[Shown], room: Room): Laid =
  ## As the window first shows it, no section's state chosen.
  layout.document(title, sections, room, Folds())

func choosing(n, selected: int, prefix = "r"): seq[Line] =
  ## A table of `n` rows ("r1" ...), with headings, the first `selected` of them selected.
  result.add ~"<th name | n>"
  for k in 1 .. n:
    result.add(
      if k <= selected:
        ~"<select <tr {prefix}{k} | {k}>>"
      else:
        ~"<tr {prefix}{k} | {k}>"
    )

func shownRows(v: View): seq[string] =
  ## The rows of the tables the window shows, by their first cell.
  v.showing.folded.linesOf.texts
    .filterIt(it.strip.startsWith("r") or it.strip.startsWith("q"))
    .mapIt(it.strip.splitWhitespace[0])

func header(v: View): string =
  v.showing.folded.linesOf[v.cursor.get.line].text

func table(prefix: string, n: int): seq[Line] =
  ## A table of `n` rows ("p1" ...), with headings.
  result.add ~"<th name | n>"
  for k in 1 .. n:
    result.add ~"<tr {prefix}{k} | {k}>"

suite "summary: with styles or as markup, printed or in the window":
  for drawing in [dwColour, dwPlain, dwMarkup]:
    test "the same lines printed and in the window, laid out unless as markup: " &
      $drawing:
      let room = room(60, drawing)
      let d = document(title, @[shown("a", @[~"<em a> text"] & table("r", 2))], room)
      let printed = d.linesOf.mapIt(it.drawnText(drawing))
      let windowed = page(d.showing(room), Position(), Around(), room, 20, keys = false)
        .mapIt(it.text)
      let row = printed.filterIt("r1" in it)
      check row.len == 1 and row[0] in windowed
      check (row[0] == "<tr r1 | 1>") == (drawing == dwMarkup)
      check printed.anyIt(it == "<em a> text") == (drawing == dwMarkup)
      check windowed[^1].contains("<hide ") == (drawing == dwMarkup)
        # (the window's own lines too)

suite "summary: a thing's text":
  test "the title, then each section after a blank line, the first too":
    let d = document(
      title, @[shown("a", @[~"<em a>", plain("a text")]), shown("b", @[~"<em b>"])], 40
    )
    check d.title.get.text == "title"
    check d.linesOf.texts == @["", "a", "a text", "", "b"]
    check d.sections.mapIt((it.name, it.first, it.kept)) ==
      @[("a", 0, @[1]), ("b", 3, @[4])]

  test "a blank line before and after each table; one a section writes is kept; side by side they are one; none ends a section":
    let d = document(
      title,
      @[
        shown("a", @[plain("a")] & table("r", 1) & @[plain("after")]),
        shown("b", @[~"<em b>", plain(""), plain(""), plain("b2"), plain("")]),
        shown("c", table("s", 1) & table("t", 1)),
      ],
      unbounded,
    )
    check d.linesOf.texts ==
      @[
        "", "a", "", "name  n", "r1    1", "", "after", "", "b", "", "b2", "",
        "name  n", "s1    1", "", "name  n", "t1    1",
      ]

  test "no blank line between a headline and the table under it, unless the section writes one":
    let d = document(
      title,
      @[
        shown("a", @[~"<em a>"] & table("r", 1) & table("s", 1)),
        shown("b", @[~"<em b>", plain("")] & table("t", 1)),
      ],
      unbounded,
    )
    check d.linesOf.texts ==
      @[
        "", "a", "name  n", "r1    1", "", "name  n", "s1    1", "", "b", "", "name  n",
        "t1    1",
      ]

  test "without colour, its lines of text start where its tables' rows do; folded, a header's mark is after that":
    let ss = @[shown("a", @[~"<em a> 12", plain("text")] & table("r", 1))]
    let d = document(title, ss, room(60, dwPlain))
    check d.linesOf.mapIt(it.plainText) ==
      @["", "  a 12", "  text", "", "  name    n", "  r1      1"]
    check d.folded(Folds(chosen: {"a": fdFolded}.toTable)).linesOf.mapIt(it.plainText) ==
      @["", "  + a 12"]
    check document(title, ss, 60).linesOf[1].text == "a 12" # (in colour, as it is)

  test "a section with nothing to show is left out":
    check document(title, @[shown("a", @[plain("")])], 40).lines.len == 0

  test "a table is unlined, its numbers to the right, its gaps a spring (`window.tableOf`); nothing wrapped":
    let ss = @[shown("a", @[~"<th name | km>", ~"<tr a | 5.5>", ~"<tr b | 12.0>"])]
    check document(title, ss, unbounded).linesOf.texts[1 .. 3] ==
      @["name    km", "a      5.5", "b     12.0"] # (as printed)
    check document(title, ss, 14).linesOf.texts[2 .. 3] ==
      @["a        5.5", "b       12.0"]
    check document(title, ss, 9).linesOf.texts[2 .. 3] == @["a     5.5", "b    12.0"]
    let three = @[shown("a", @[~"<th a | b | c>", ~"<tr x | 1 | 2>"])]
    check document(title, three, 40).linesOf.texts[1 .. 2] ==
      @["a    b    c", "x    1    2"]
    let xs = "x".repeat(60)
    let long = @[shown("a", @[~"<th name | from>", ~"<tr a | {xs}>"])]
    check document(title, long, 20).linesOf[2].width == 65 # (not wrapped to the room)

  test "a table's headings and first column are known to the window, so that they stay":
    let d = document(title, @[shown("a", @[~"<em a>"] & table("r", 2))], unbounded)
    check d.heading == @[none(int), none(int), some(2), some(2), some(2)]
    check d.frozen[3] == "name  ".len # (the first column and its gap)

  test "a line is widened to the room where it says, in fill, the title too; printed (boundless), nothing is":
    let t = ~"<em title><fill><hide x>"
    let ss = @[shown("a", @[~"a<fill>b"])]
    check document(t, ss, 12).title.get.text == "title      x"
    check document(t, ss, 12).linesOf.texts == @["", "a          b"]
    check document(t, ss, room(12).boundless).whole.texts == @["title x", "", "a b"]

suite "summary: a section's three states, in the window":
  func laidAs(ss: seq[Shown]): LaidAs =
    result = proc(room: Room, folds: Folds): Laid =
      layout.document(plain("title"), ss, room, folds)

  test "some of its rows selected, a section opens on them (o); Enter shows all (-), folds it (+), and so on":
    let laid = laidAs(@[shown("a", @[~"<em a> 3"] & choosing(3, 1))])
    var v = opened(laid, Folds(), 60, 20)
    check v.header == "o a 3" and v.shownRows == @["r1"]
    v = v.stepped(mvEnter, 60, 20)
    check v.header == "- a 3" and v.shownRows == @["r1", "r2", "r3"]
    v = v.stepped(mvEnter, 60, 20)
    check v.header == "+ a 3" and v.shownRows.len == 0
    v = v.stepped(mvEnter, 60, 20)
    check v.header == "o a 3" and v.shownRows == @["r1"]

  test "all its rows selected, a section still has `o`: it says what Enter on a name there opens":
    let laid = laidAs(@[shown("a", @[~"<em a> 2"] & choosing(2, 2))])
    var v = opened(laid, Folds(), 60, 20)
    check v.header == "o a 2" and v.shownRows == @["r1", "r2"]
    v = v.stepped(mvEnter, 60, 20)
    check v.header == "- a 2" and v.shownRows == @["r1", "r2"]

  test "none of its rows selected, a table of things shows none (o); a table of no things cannot be selected: no `o`":
    var things = shown("a", @[~"<em a> 2"] & choosing(2, 0))
    things.pieces = things.pieces.withThings(
      @[some(Things(subject: "climbs", column: 0, ids: @[1'i64, 2]))]
    )
    let v = opened(laidAs(@[things]), Folds(), 60, 20)
    check v.header == "o a 2" and v.shownRows.len == 0
    check v.stepped(mvEnter, 60, 20).shownRows == @["r1", "r2"]
    let plainRows = laidAs(@[shown("a", @[~"<em a> 2"] & choosing(2, 0))])
    var w = opened(plainRows, Folds(), 60, 20)
    check w.header == "- a 2" and w.shownRows == @["r1", "r2"]
    w = w.stepped(mvEnter, 60, 20)
    check w.header == "+ a 2"
    check w.stepped(mvEnter, 60, 20).header == "- a 2"

  test "in the summary of `--all`, a section opens on all its rows":
    let laid = laidAs(@[shown("a", @[~"<em a> 3"] & choosing(3, 1))])
    let v = opened(laid, Folds(all: true), 60, 20)
    check v.header == "- a 3" and v.shownRows == @["r1", "r2", "r3"]
    check v.stepped(mvEnter, 60, 20).stepped(mvEnter, 60, 20).header == "o a 3"

  test "showing the selected, a table with none of them is left out, headings and all":
    let laid =
      laidAs(@[shown("a", @[~"<em a> 4"] & choosing(2, 1) & choosing(2, 0, "q"))])
    let v = opened(laid, Folds(), 60, 20)
    check v.shownRows == @["r1"]
    check v.showing.folded.linesOf.texts.countIt(it.strip.startsWith("name")) == 1
    check v.stepped(mvEnter, 60, 20).shownRows == @["r1", "r2", "q1", "q2"]

  test "+ opens every section to all its rows, - folds them; the states are kept by name for the next text":
    let ss = @[
      shown("a", @[~"<em a> 3"] & choosing(3, 1)),
      shown("b", @[~"<em b> 1"] & choosing(1, 1)),
    ]
    var v = opened(laidAs(ss), Folds(), 60, 30).stepped(mvOpenAll, 60, 30)
    check v.shownRows == @["r1", "r2", "r3", "r1"]
    check opened(laidAs(ss), v.showing.folds, 60, 30).shownRows == v.shownRows
    v = v.stepped(mvFoldAll, 60, 30)
    check v.shownRows.len == 0 and
      v.showing.folded.linesOf.texts.filterIt(it.len > 0) == @["+ a 3", "+ b 1"]

  test "a table's rows know their things, the selected alone too":
    var picked = choosing(3, 1)
    picked[3] = ~"<select <tr r3 | 3>>"
    let piece = blockOf(@[~"<em a> 3"] & picked).withThings(
        @[some(Things(subject: "climbs", column: 0, ids: @[10'i64, 20, 30]))]
      )
    func things(v: View): seq[int64] =
      v.showing.folded.lines
        .filterIt(it.table.isSome and it.table.get.thing.isSome)
        .mapIt(it.table.get.thing.get.id)

    var v = opened(laidAs(@[Shown(name: "a", pieces: piece)]), Folds(), 60, 20)
    check v.shownRows == @["r1", "r3"] and v.things == @[10'i64, 30]
    check v.stepped(mvEnter, 60, 20).things == @[10'i64, 20, 30]

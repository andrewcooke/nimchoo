import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[line, markup]
import nimchoo/pkg/library/ui/window
import nimchoo/pkg/view/summary/[blocks, layout]
import ../../support/rooms

func shown(name: string, lines: seq[Line]): Shown =
  Shown(name: name, pieces: blockOf(lines))

func texts(ls: seq[Line]): seq[string] =
  ls.mapIt(it.text)

let title = plain("title")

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
      let printed = d.lines.mapIt(it.drawnText(drawing))
      let windowed =
        page(d, Position(), Around(), room, 20, keys = false).mapIt(it.text)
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
    check d.lines.texts == @["", "a", "a text", "", "b"]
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
      0,
    )
    check d.lines.texts ==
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
      0,
    )
    check d.lines.texts ==
      @[
        "", "a", "name  n", "r1    1", "", "name  n", "s1    1", "", "b", "", "name  n",
        "t1    1",
      ]

  test "a section with nothing to show is left out":
    check document(title, @[shown("a", @[plain("")])], 40).lines.len == 0

  test "a table is unlined, at its natural width (nothing wrapped), its numbers to the right; in a wider room, a space more a gap at most":
    let ss = @[shown("a", @[~"<th name | km>", ~"<tr a | 5.5>", ~"<tr b | 12.0>"])]
    check document(title, ss, 0).lines.texts[1 .. 3] ==
      @["name    km", "a      5.5", "b     12.0"]
    check document(title, ss, 14).lines.texts[2 .. 3] == @["a       5.5", "b      12.0"]
    let three = @[shown("a", @[~"<th a | b | c>", ~"<tr x | 1 | 2>"])]
    check document(title, three, 40).lines.texts[1 .. 2] == @["a   b   c", "x   1   2"]
    check document(title, three, 8).lines.texts[2] == "x   1  2" # (what room there is)
    check document(title, three, 7).lines.texts[2] == "x  1  2" # (none: as it is)
    let xs = "x".repeat(60)
    let long = @[shown("a", @[~"<th name | from>", ~"<tr a | {xs}>"])]
    check document(title, long, 20).lines[2].width == 66 # (not wrapped to the room)

  test "a table's headings and first column are known to the window, so that they stay":
    let d = document(title, @[shown("a", @[~"<em a>"] & table("r", 2))], 0)
    check d.heading == @[none(int), none(int), some(2), some(2), some(2)]
    check d.frozen[3] == "name  ".len # (the first column and its gap)

  test "a line is widened to the room where it says, in fill, the title too; printed (boundless), nothing is":
    let t = ~"<em title><fill><hide x>"
    let ss = @[shown("a", @[~"a<fill>b"])]
    check document(t, ss, 12).title.get.text == "title      x"
    check document(t, ss, 12).lines.texts == @["", "a          b"]
    check document(t, ss, room(12).boundless).whole.texts == @["title x", "", "a b"]

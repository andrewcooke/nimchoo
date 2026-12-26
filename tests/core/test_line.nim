import std/[sequtils, strutils, unittest]
import nimchoo/core/line
import ../support/[rooms, sources, styles]

suite "lines: measuring and cutting":
  test "width counts the columns of a terminal, over all spans":
    check width(@[span("abc"), span("de")]) == 5
    check width(@[span("héllo")]) == 5
    check width(@[span("北京"), span("x")]) == 5
    check width(@[]) == 0
    check text(@[span("ab"), span("cd", "bad")]) == "abcd"

  test "a line that fits is not changed":
    let line = @[span("abc", "bad"), span("def")]
    check line.truncated(6) == line
    check line.truncated(10) == line

  test "a line that is too long is cut, ending in an ellipsis":
    let line = @[span("abc", "bad"), span("def", "good")]
    check text(line.truncated(4)) == "abc…"
    check text(line.truncated(5)) == "abcd…"
    check width(line.truncated(4)) == 4
    check width(line.truncated(5)) == 5

  test "a line of wide characters is cut at a column, never wider than asked":
    let line = @[span("北京市海淀区")]
    check text(line.truncated(5)) == "北京…"
    check width(line.truncated(5)) == 5
    check width(line.truncated(6)) == 5 # (the third would cross the edge)

  test "a line's columns from one to another, each piece in its styles":
    let line = @[span("abc", "bad"), span("defg", "good")]
    check line.sliced(1, 5).text == "bcde"
    check styleOf(line.sliced(1, 5)[0]) == "bad" and
      styleOf(line.sliced(1, 5)[1]) == "good"
    check line.sliced(3, 7) == @[span("defg", "good")]
    check line.sliced(5, 20).text == "fg"
    check line.sliced(8, 10).len == 0

  test "a wide character crossing an edge is a space for each of its columns inside":
    let line = @[span("a北京b")] # (columns: a 0, 北 1-2, 京 3-4, b 5)
    check line.sliced(2, 6).text == " 京b"
    check line.sliced(0, 2).text == "a "
    check line.sliced(0, 3).text == "a北"

  test "as drawn: literal text with its backticks where there is no colour, so that its columns are what is drawn":
    let line = @[span("run "), span("nch", "code")]
    check line.asDrawn(dwPlain).text == "run `nch`"
    check line.asDrawn(dwColour).text == "run nch"
    check line.asDrawn(dwColour).spans[^1].styles == @[styleName"code"]
    check line.asDrawn(dwPlain).spans[^1].styles.len == 0
      # (its stand-in in place of its style)

  test "the cut keeps the look of what it cuts":
    let cut = @[span("abc", "bad"), span("def", "good")].truncated(5)
    check styleOf(cut[0]) == "bad"
    check styleOf(cut[1]) == "good"
    check cut[^1].text == "…"
    check styleOf(cut[^1]) == "good"

  test "cuts fall between characters, not inside them":
    check text(@[span("héllo wörld")].truncated(6)) == "héllo…"

  test "nothing fits in no room, a column holds the ellipsis":
    check @[span("abc")].truncated(0).len == 0
    check @[span("abc")].truncated(-3).len == 0
    check text(@[span("abc")].truncated(1)) == "…"

suite "lines: merging":
  test "spans of the same style side by side become one, with the spaces between them":
    let l = merged(
      @[span("a", "select"), span("  "), span("b", "select"), span("  "), span("c")]
    )
    check l.len == 2
    check l[0].text == "a  b" and styleOf(l[0]) == "select"
    check l[1].text == "  c" and l[1].styles.len == 0

  test "spaces between different styles, or text that is not space, stay as they are":
    check merged(@[span("a", "good"), span(" "), span("b", "bad")]).len == 3
    check merged(@[span("a", "good"), span("x"), span("b", "good")]).len == 3
    check merged(@[span("a"), span("b")]).len == 1

  test "the selection is one band: the lines of a table between its cells join it, in pieces too; no other style does":
    let l = merged(
      @[
        span("a", "select"),
        span("  "),
        span(" │ "),
        span("b", "select"),
        span(" │ c"),
      ]
    )
    check l.len == 2 and l[0].text == "a   │ b" and styleOf(l[0]) == "select"
    check merged(@[span("a", "code"), span(" │ "), span("b", "code")]).len == 3

suite "lines: stand-ins where there is no colour":
  test "each run of the selection has a `*` before it, once, and only without colour":
    let line =
      @[span("a "), span("b", "select"), span(" c", "select", "alt"), span(" d")]
    check line.drawnText(dwPlain) == "a *b c d"
    check line.drawnText(dwColour) == "a b c d"
    check line.drawnWidth(dwPlain) == line.width + 1
  test "in a warning, literal text keeps its backticks, with colour or without":
    let warning = @[span("see ", "warn"), span("nch", "warn", "code")]
    check warning.drawnText(dwColour) == "see `nch`"
    check warning.drawnText(dwPlain) == "see `nch`"
  test "the lead of styles: the columns their stand-ins put before text in them":
    check lead(@[styleName"select"], dwPlain) == 1
    check lead(@[styleName"select"], dwColour) == 0
    check lead(@[styleName"alt"], dwPlain) == 0

suite "lines: painted as markup":
  test "markup is laid out as colour is: only plain has stand-ins":
    check pnMarkup.drawing == dwColour and pnColour.drawing == dwColour
    check pnPlain.drawing == dwPlain
  test "a room with a width widens, whatever is painted; one without does not":
    check room(80).widens and room(80, dwPlain).widens and not room(unbounded).widens

suite "lines: wrapping":
  test "a cell is wrapped by words as text is, and each word keeps its style":
    let line = @[span("one two "), span("three", "code"), span(" four")]
    let ls = line.wrapped(9)
    check ls.mapIt(it.text) == @["one two", "three", "four"]
    check ls[1] == @[span("three", "code")]
    check plain("a.  b").wrapped(80).mapIt(it.text) ==
      @["a.  b"] # (two spaces after a full stop stay)
    check plain("a\nb").wrapped(80).len == 2 # (a newline starts a line)
    check plain("end.  Next one").wrapped(4).mapIt(it.text) ==
      @["end.", "Next", "one"] # (no line starts with the second space of a full stop)

  test "a phrase in one style keeps the style over its spaces, across lines too":
    let ls = @[span("x "), span("in a style", "em"), span(" y")].wrapped(80)
    check ls == @[@[span("x "), span("in a style", "em"), span(" y")]]

  test "what is typed (a code span) moves whole to the next line; only one wider than the room is broken":
    let ls =
      @[span("give it "), span("--zones PCT,PCT...", "code"), span(" now")].wrapped(20)
    check ls.mapIt(it.text) == @["give it", "--zones PCT,PCT...", "now"]
    check @[span("--a b c d e f", "code")].wrapped(6).mapIt(it.text) ==
      @["--a b", "c d e", "f"] # (wider than the room: broken at its spaces)

suite "lines: stripping":
  test "the spaces at the end go, a span of nothing but spaces too (as unicode.strip leaves it)":
    check @[span("a"), span("b ", "code"), span("  ")].stripped ==
      @[span("a"), span("b", "code")]
    check plain("   ").stripped.len == 0

  test "a piece kept whole is not broken where it has spaces":
    let ls = @[span("aaaa " & unbroken("route (importer)") & " b")].wrapped(10)
    check ls.mapIt(it.text) == @["aaaa", unbroken("route (importer)"), "b"]

suite "lines: shades pass through":
  test "a shade is a number inside a style, like any other: cutting, merging, wrapping, alternating and bands keep it":
    let a = shaded("fitness", 0.37)
    let b = shaded("fitness", 0.38)
    check a.mapIt($it) == @["fitness", "0.37"] and $shaded("x", 1.5)[1] == "1.00" and
      $shaded("x", -1)[1] == "0.00"
    let l = @[Span(text: "ab", styles: a), Span(text: "cd", styles: b)]
    check truncated(l, 3)[0].styles == a
    check merged(l).len == 2 # (two shades are two looks)
    check wrapped(l, 80)[0].mapIt(it.styles) == @[a, b]
    check alternated(l)[0].styles.mapIt($it) == @["alt", "fitness", "0.37"]
    check alternated(alternated(l)) == alternated(l)
    check within(l, styleName"select")[0].styles == @[styleName"select"] & a

suite "line: rooms":
  test "a room is made by `room`, `sized` or `boundless`, never field by field, so that its drawing goes with it":
    for s in sources("src"):
      if s.path != "src/nimchoo/core/line.nim":
        var at = s.text.find("Room(")
        while at >= 0:
          if at == 0 or s.text[at - 1] notin IdentChars: # (`cursorRoom(` is not one)
            checkpoint s.path & " builds a room field by field"
            fail()
          at = s.text.find("Room(", at + 1)

suite "lines: figures written as one":
  test "a faint dot between them, and none beside one alone":
    check dotted(lineOf(Amount("4h55m")), lineOf(Amount("5h57m"))).plainText ==
      "4h55m·5h57m"
    check dotted(plain("a"), plain("b")).markupOf == "a<hide ·>b"
    check dotted(plain("a")).markupOf == "a"
  test "the greatest is marked before its number":
    check greatest(Amount("49.7kmh")).markupOf == "<hide ⌈>49.7<unit kmh>"

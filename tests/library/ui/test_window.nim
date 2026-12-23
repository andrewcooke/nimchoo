import std/[options, sequtils, strutils, sugar, tables, unittest]
import nimchoo/core/[columns, globals, keys, line, markup, tabular, theme]
import nimchoo/pkg/library/ui/[laidout, pager, screen, window]
import ../../support/[laid, pieces, rooms]

func texts(ls: seq[Line]): seq[string] =
  ls.mapIt(it.text)

func page(
    t: Laid, p: Position, around: Around, room: Room, keys: bool, cursor = none(Cursor)
): seq[Line] =
  ## The page's lines as drawn, their spans looked into (a text with no sections, as there is nothing to fold).
  window.page(t.showing(room), p, around, room, keys, cursor).mapIt(it.spans)

func viewOf(t: Laid, at = Position(), cursor: tuple[line, column: int]): View =
  ## A view of the text, unfolded, the window at `at` and the cursor at `cursor` (in colour).
  result = opened(t.fixed, Choices(), (60, 1000))
  result.at = at
  result.cursor = some(cursor)

func viewOf(t: Laid, at: Position): View =
  ## A view of the text, unfolded, the window at `at`, with no cursor.
  result = opened(t.fixed, Choices(), (60, 1000))
  result.at = at
  result.cursor = none(Cursor)

func rowsOf(rows: seq[seq[Line]], styles: seq[StyleName] = @[]): Ruled =
  ## A table without headings, of the rows' cells (each row in `styles`), at its natural width.
  ruledRows(grid(rows.mapIt(row(it, styles))), room(unbounded))

func blanks(n: int): seq[Line] =
  ## A text of `n` blank lines: no place of the cursor on any.
  for k in 1 .. n:
    result.add plain("")

func numbered(n: int): seq[Line] =
  ## A text of `n` lines, "line 1" ...
  for k in 1 .. n:
    result.add plain("line " & $k)

func listed(n: int, room: Room, from0 = "from somewhere"): Laid =
  ## A table of `n` rows ("2026-01-01  row k  from ..."), its headings first, at its natural width.
  var table = grid(@["start", "what", "from"])
  for k in 1 .. n:
    table.rows.add row(@[plain("2026-01-01"), plain("row " & $k), plain(from0)])
  tableOf(ruledRows(table, room.boundless), room)

suite "window: the keys":
  test "the arrows move the cursor; j k move a line, h l sideways; space, PgDn, PgUp and b a page; Home, End, g and G to the ends":
    check moveOf(Key(kind: kkUp)) == mvCellUp
    check moveOf(Key(kind: kkDown)) == mvCellDown
    check moveOf(Key(kind: kkLeft)) == mvCellLeft
    check moveOf(Key(kind: kkRight)) == mvCellRight
    check moveOf(Key(kind: kkChar, c: 'k')) == mvLineUp
    check moveOf(Key(kind: kkChar, c: 'j')) == mvLineDown
    check moveOf(Key(kind: kkChar, c: 'h')) == mvLeft
    check moveOf(Key(kind: kkChar, c: 'l')) == mvRight
    check moveOf(Key(kind: kkChar, c: ' ')) == mvPageDown
    check moveOf(Key(kind: kkChar, c: ' '), paging = true) == mvPageOrNext
      # (through texts, a page, or the next once the end is shown)
    check moveOf(Key(kind: kkPageDown), paging = true) == mvPageDown
    check moveOf(Key(kind: kkPageUp)) == mvPageUp
    check moveOf(Key(kind: kkChar, c: 'b')) == mvPageUp
    check moveOf(Key(kind: kkHome)) == mvTop
    check moveOf(Key(kind: kkChar, c: 'G')) == mvEnd
    check moveOf(Key(kind: kkChar, c: 'n')) == mvNext
    check moveOf(Key(kind: kkChar, c: 'p')) == mvPrevious
    check moveOf(Key(kind: kkRight, shift: true)) == mvNext
    check moveOf(Key(kind: kkLeft, shift: true)) == mvPrevious
    check moveOf(Key(kind: kkHome, shift: true)) == mvFirst
    check moveOf(Key(kind: kkEnd, shift: true)) == mvLast
    check moveOf(Key(kind: kkUp, shift: true)) == mvCellUp

  test "q, Ctrl-C and the end of the input quit; Esc and Backspace go back; ? shows the keys; anything else stays":
    check moveOf(Key(kind: kkChar, c: 'q')) == mvQuit
    check moveOf(Key(kind: kkChar, c: '\x03')) == mvQuit
    check moveOf(Key(kind: kkChar, c: '\e')) == mvBack
    check moveOf(Key(kind: kkChar, c: '\x7f')) == mvBack
    check moveOf(Key(kind: kkEnded)) == mvQuit
    check moveOf(Key(kind: kkChar, c: '?')) == mvKeys
    check moveOf(Key(kind: kkInterrupted)) == mvStay
    check moveOf(Key(kind: kkOther)) == mvStay
    check moveOf(Key(kind: kkChar, c: 'x')) == mvStay

suite "window: where it may be":
  let text = textOf(numbered(100), 200).unfolded
  proc at(top: int, m: Move): int =
    moved(Position(top: top), m, text, (40, 21)).top

  test "a move is held to the text: never before its start, never so far that the window shows less than it could":
    check at(0, mvLineUp) == 0
    check at(0, mvLineDown) == 1
    check at(0, mvPageDown) == 19
      # (a page is the window less a line, which stays in sight)
    check at(75, mvPageDown) == 80
    check at(10, mvPageUp) == 0
    check at(30, mvTop) == 0
    check at(0, mvEnd) == 80
    check moved(Position(), mvEnd, textOf(numbered(10), 200).unfolded, (40, 21)).top == 0
      # (a text shorter than the window)
    check at(90, mvStay) == 80 # (the window made taller)

  test "space through texts: a page while there is more to see, the next text once the end is shown":
    check settled(mvPageOrNext, Position(top: 0), text, (40, 21)) == mvPageOrNext
    check at(0, mvPageOrNext) == 19 # (as a page down)
    check settled(mvPageOrNext, Position(top: 75), text, (40, 21)) == mvPageOrNext
      # (the last lines not yet shown)
    check settled(mvPageOrNext, Position(top: 80), text, (40, 21)) == mvNext
    check settled(
      mvPageOrNext, Position(), textOf(numbered(10), 200).unfolded, (40, 21)
    ) == mvNext # (a text that fits)
    check settled(mvPageDown, Position(top: 80), text, (40, 21)) == mvPageDown
      # (only space: PgDn stays a page)

  test "sideways, eight columns a key, as far as the widest line goes past the window":
    let wide = textOf(@[plain("x".repeat(60)), plain("y")], 200).unfolded
    check moved(Position(), mvRight, wide, (40, 10)).leftOf(0) == 8
    check moved(Position(lefts: @[16]), mvRight, wide, (40, 10)).leftOf(0) == 20
    check moved(Position(lefts: @[4]), mvLeft, wide, (40, 10)).leftOf(0) == 0
    check moved(Position(), mvRight, textOf(numbered(3), 200).unfolded, (40, 10)).leftOf(
      0
    ) == 0 # (nothing wider than the window)

  test "the status line takes the last row":
    check textRows((40, 24)) == 23
    check textRows((40, 1)) == 1

suite "window: what fits is printed":
  test "a text fits when it, its last line and the prompt are as high as the window at most, and none is wider":
    let last = some(plain("done: 3 of 3 activities"))
    check fits(numbered(21), last, 80, 23)
    check not fits(numbered(22), last, 80, 23)
    check fits(numbered(22), none(Line), 80, 23)
    check not fits(@[plain("x".repeat(81))], last, 80, 23)

suite "window: a table":
  test "its gaps a spring: squeezed to minGap in a narrow window, grown to maxGap in a wide one; its first column stays":
    func row(t: Laid): string =
      t.linesOf[1].text

    let gap = (n: int) => " ".repeat(n)
    check row(listed(3, 200)) ==
      "2026-01-01" & gap(maxGap) & "row 1" & gap(maxGap) & "from somewhere"
      # (no wider, however wide the window)
    check row(listed(3, 34)) == "2026-01-01   row 1  from somewhere"
      # (as wide as the window: the first gap first)
    check row(listed(3, 33)) ==
      "2026-01-01" & gap(printGap) & "row 1" & gap(printGap) & "from somewhere"
    check row(listed(3, 32)) == "2026-01-01 row 1  from somewhere"
    check row(listed(3, 10)) ==
      "2026-01-01" & gap(minGap) & "row 1" & gap(minGap) & "from somewhere"
      # (no narrower: the window scrolls)
    let t = listed(3, 200)
    check t.frozen.allIt(it == t.linesOf[1].text.find("row"))
      # ("2026-01-01" and the gap that follows)
    check t.heading == @[some(0), some(0), some(0), some(0)]
    check listed(3, room(unbounded)).row ==
      "2026-01-01" & gap(printGap) & "row 1" & gap(printGap) & "from somewhere"
      # (printed: as `ruled` lays it out)

  test "without colour, a row starts plainLead columns in, and the window squeezes its gaps to plainMinGap, no further":
    let plain = (n: int) => room(n, dwPlain)
    check listed(3, plain(unbounded)).linesOf[1].plainText ==
      " ".repeat(plainLead) & "2026-01-01" & " ".repeat(printGap) & "row 1" &
      " ".repeat(printGap) & "from somewhere"
    check listed(3, plain(10)).linesOf[1].plainText ==
      " ".repeat(plainLead) & "2026-01-01" & " ".repeat(plainMinGap) & "row 1" &
      " ".repeat(plainMinGap) & "from somewhere"
    check listed(3, plain(200)).frozen[1] == plainLead + "2026-01-01".len + maxGap
      # (the columns before the first stay with it)

  test "printed to a terminal, as the window lays it out for its width; elsewhere, as `ruled` does":
    let laid: LaidOut = proc(room: Room): Laid =
      listed(1, room)
    check printedOf(laid, 200, terminal = true)[1].text ==
      "2026-01-01" & " ".repeat(maxGap) & "row 1" & " ".repeat(maxGap) & "from somewhere"
      # (as in the window: only the height decides which)
    check printedOf(laid, 200, terminal = false)[1].text ==
      "2026-01-01" & " ".repeat(printGap) & "row 1" & " ".repeat(printGap) &
      "from somewhere"

  test "each line of a table knows the row it shows: the headings -1, a row wrapped over lines on each of them":
    check listed(2, 40).row == @[some(-1), some(0), some(1)]
    let wrapped = ruledRows(
      grid(@["n", "v"], @[row(@[plain("aa bb"), plain("x")])]),
      room(40).boundless,
      narrow = 3,
    )
    check tableOf(wrapped, 40).row == @[some(-1), some(0), some(0)]
    check (textOf(numbered(1), 40) & listed(1, 40)).row ==
      @[none(int), some(-1), some(0)] # (a line of text is in no table)
    check tableOf(rowsOf(numbered(2).mapIt(@[it])), 40).heading ==
      @[none(int), none(int)] # (no row -1: no headings to stay)

  test "one text after another: a table's headings are found where they now are":
    let t = textOf(numbered(2), 200) & listed(2, 40)
    check t.heading == @[none(int), none(int), some(2), some(2), some(2)]
    check t.frozen[0] == 0 and t.frozen[2] > 0

  test "scrolled sideways, the first column stays, and the line is marked where it goes on past an edge":
    let t = listed(1, 20, from0 = "a long way from anywhere at all")
    let p = page(t, Position(lefts: @[8]), Around(), (20, 4), keys = false)
    let row = p[1]
    check row.text.startsWith("2026-01-01 ‹") # (squeezed: it does not fit)
    check row.text.endsWith("›")
    check row.width == 20
    check row.anyIt(it.text == "‹" and styleName"hide" in it.styles)
    check page(t, Position(), Around(), (20, 4), keys = false)[1].text ==
      "2026-01-01 row 1 a ›"

  test "scrolled sideways, what fits stays still: a line of text that fits, and a table all of whose lines do":
    let wide = listed(1, 20, from0 = "a long way from anywhere at all")
    let narrow = tableOf(rowsOf(@[@[plain("a"), plain("b")]]), 20)
    let t =
      textOf(@[plain("a title")], 20) & wide & narrow &
      textOf(@[plain("x".repeat(30))], 20)
    let p = page(t, Position(lefts: @[8]), Around(), (20, 8), keys = false)
    check p[0].text == "a title" # (text that fits)
    check p[2].text.startsWith("2026-01-01 ‹") # (the wide table moves)
    check p[3].text.startsWith("a") and "‹" notin p[3].text
      # (the narrow one stays: it fits, widened)
    check p[4].text.startsWith("‹") # (text wider than the window moves)
  test "a table moves as one: a short row of a wide table moves with the others":
    let rows = @[@[plain("a"), plain("b")], @[plain("c"), plain("y".repeat(30))]]
    let p = page(
      tableOf(rowsOf(rows), 20), Position(lefts: @[8]), Around(), (20, 4), keys = false
    )
    check p[0].text.startsWith("a ‹")
  test "a picture moves as one: a short line of a wide picture moves with the others":
    let t = pictureOf(picturing(@[plain("ab"), plain("y".repeat(30))]))
    let p = page(t, Position(lefts: @[8]), Around(), (20, 4), keys = false)
    check p[0].text.startsWith("‹") and p[1].text.startsWith("‹")
  test "a mark is in the styles of the row it is in (the selection, alt), and dim":
    let row = @[plain("2026-01-01"), plain("a long way from anywhere at all")]
    let t = tableOf(rowsOf(@[row], @[styleName"select"]), 20)
    let marks = page(t, Position(lefts: @[8]), Around(), (20, 3), keys = false)[0].filterIt(
      it.text in ["‹", "›"]
    )
    check marks.len == 2
    check marks.allIt(
      it.styles == @[styleName"alt", styleName"select", styleName"hide"]
    ) # (the first row: alt)

  test "the headings stay at the top once they have gone off it; the last row can still be reached":
    let t = listed(30, 40)
    let p = page(t, Position(top: 10), Around(), (40, 6), keys = false)
    check p[0].text.startsWith("start")
    check p[1].text.contains("row 11") # (over row 10)
    let last = moved(Position(), mvEnd, t.unfolded, (40, 6))
    check page(t, last, Around(), (40, 6), keys = false)[4].text.contains("row 30")

  test "every line down shows the next line, as the headings come to stay and as the table ends; a page misses none":
    let t = listed(8, 40) & textOf(numbered(12), 40)
    proc last(p: Position): string =
      page(t, p, Around(), (40, 6), keys = false)[4].text

    var p = Position()
    for k in 5 .. t.len - 1:
      p = moved(p, mvLineDown, t.unfolded, (40, 6))
      check p.last == t.linesOf[k].text
    var seen: seq[string]
    p = Position()
    for _ in 1 .. 10:
      seen.add page(t, p, Around(), (40, 6), keys = false).mapIt(it.text)
      p = moved(p, mvPageDown, t.unfolded, (40, 6))
    check t.linesOf.allIt(it.text in seen)
    for _ in 1 .. 10:
      let lines = page(t, p, Around(), (40, 6), keys = false).mapIt(it.text)
      let first = (if lines[0] == t.linesOf[0].text: lines[1]
      else: lines[0]) # (under the headings, if they are there)
      let q = moved(p, mvPageUp, t.unfolded, (40, 6))
      check q.top == 0 or
        first in page(t, q, Around(), (40, 6), keys = false).mapIt(it.text)
      p = q
    check p.top == 0

suite "window: the page":
  test "the page is as high as the window: the lines from the window's first, blank rows after the end, the status line":
    let p = page(
      textOf(numbered(30), 200), Position(top: 5), Around(), (40, 10), keys = false
    )
    check p.len == 10
    check p[0].text == "line 6" and p[8].text == "line 14"
    let short =
      page(textOf(numbered(3), 200), Position(), Around(), (40, 10), keys = false)
    check short.len == 10 and short[3].len == 0 and short[8].len == 0

  test "the status line: the rows shown of how many (not the headings), arrows where there is more, the last line, and ? keys at the right":
    let last = some(~"done: <select 30> of 1,121 activities")
    let t = listed(30, 70)
    let s = page(t, Position(top: 5), Around(last: last), (70, 10), keys = false)[^1]
    check s.text.startsWith("6–13 of 30 ↑ ↓ · done: 30 of 1,121 activities")
    check s.text.endsWith("? keys")
    check s.width == 70
    check page(t, Position(), Around(last: last), (70, 10), keys = false)[^1].text.startsWith(
      "1–8 of 30 ↓ ·"
    )
    let wide = listed(3, 30, from0 = "a long way from anywhere at all")
    check page(wide, Position(lefts: @[8]), Around(), (30, 10), keys = false)[^1].text.startsWith(
      "1–3 of 3 ← →"
    )
    check page(wide, Position(), Around(), (30, 10), keys = false)[^1].text.startsWith(
      "1–3 of 3 → "
    )

  test "a status line wider than the window is cut to it; so are the lines":
    let p = page(
      textOf(@[plain("x".repeat(50))], 200),
      Position(),
      Around(last: some(plain("y".repeat(60)))),
      (30, 5),
      false,
    )
    check p.allIt(it.width <= 30)

  test "the title is the first line, widened to the window where it says, scrolling with the text, with no place of the cursor":
    let t = textOf(numbered(30), 40).titled(~"<em title><fill>x", 40)
    let top = page(t, Position(), Around(), (40, 6), keys = false)
    check top[0].text == "title" & " ".repeat(34) & "x"
    check top[1].text == "line 1"
    let p = page(t, Position(top: 10), Around(), (40, 6), keys = false)
    check p[0].text == "line 10" and p.len == 6
    check moved(Position(), mvEnd, t.unfolded, (40, 6)).top == 26
    check t.unfolded.placesOf(room(40))[0].len == 0
    check opened(t.fixed, Choices(), (40, 6)).cursor.get.line == 1

  test "the status line of a text in sections, paged through: its place, the section at the top, those below":
    let t = (
      textOf(numbered(3), 60).section("ride", @[0]) &
      textOf(numbered(5), 60).section("efforts", @[0]) &
      textOf(numbered(4), 60).section("zones", @[0])
    )
    let s = page(
      t, Position(top: 4), Around(place: some((2, 1104))), (60, 4), keys = false
    )[^1]
    check s.text.startsWith("3/1,104 · efforts · 5–7 of 12 ↑ ↓ · below: zones")
    check page(t, Position(), Around(place: some((0, 2))), (60, 13), keys = false)[^1].text.startsWith(
      "1/2 · ride · 1–12 of 12  "
    ) # (all of it shown: no arrows, nothing below)

  test "paging through texts, ? shows n and p (and Shift with the arrows), and Shift Home End, too":
    check "n p (Shift ← →), space at the end: the next, the previous" in
      keysLine(true, false).text
    check "space PgDn, PgUp b: a page" in keysLine(true, false).text
    check "Shift Home End: the first, the last" in keysLine(true, false).text
    check "Shift" notin keysLine(false, false).text
    check "n p" notin keysLine(false, false).text
    check "Tab Shift-Tab: a section" in keysLine(false, true).text

  test "? shows the keys in place of the status line":
    let p =
      page(textOf(numbered(30), 200), Position(), Around(), (200, 10), keys = true)
    check p[^1].text == keysLine(false, false).text

suite "window: folding":
  func sectioned(): Laid =
    ## Three sections, each a blank line, a header, a second headline line, and two lines more.
    for name in ["ride", "efforts", "zones"]:
      result =
        result &
        textOf(
          @[
            plain(""),
            ~"<em {name}> 12",
            plain(name & " too"),
            plain(name & " 1"),
            plain(name & " 2"),
          ],
          60,
        )
        .section(name, @[1, 2], heads = @[Headed(title: 0 .. 0)])

  test "Tab and Shift-Tab move the cursor from header to header; Enter folds; - and = its section a step less or more, _ and + every section":
    check moveOf(Key(kind: kkChar, c: '\t')) == mvHeaderNext
    check moveOf(Key(kind: kkBackTab)) == mvHeaderPrevious
    check moveOf(Key(kind: kkChar, c: '\r')) == mvEnter
    check moveOf(Key(kind: kkChar, c: '-')) == mvSectionLess
    check moveOf(Key(kind: kkChar, c: '=')) == mvSectionMore
    check moveOf(Key(kind: kkChar, c: '_')) == mvShowLess
    check moveOf(Key(kind: kkChar, c: '+')) == mvShowMore

  test "folded, a section shows the lines before its header and its headline; its header marked":
    let t = sectioned()
    let f = t.folded(Choices(folds: {"efforts": fdFolded}.toTable), room(unbounded))
    check f.linesOf.texts ==
      @[
        "", "- ride 12", "ride too", "ride 1", "ride 2", "", "+ efforts 12",
        "efforts too", "", "- zones 12", "zones too", "zones 1", "zones 2",
      ]
    check f.sections.mapIt(it.first) == @[0, 5, 8]

  test "a table folded away takes its headings with it":
    let b = (textOf(@[plain(""), plain("b")], 40) & listed(2, 40)).section("b", @[1])
    let t = textOf(@[plain(""), plain("a")], 40).section("a", @[1]) & b
    check t.folded(Choices(), room(unbounded)).heading[4] == some(4)
    let f = t.folded(Choices(folds: {"b": fdFolded}.toTable), room(unbounded))
    check f.lines.len == 4 and f.heading.allIt(it.isNone)

  test "the cursor moves from header to header, the window moving to show it, and stops at the ends":
    let t = sectioned()
    var v = opened(t.fixed, Choices(), (60, 5))
    check v.cursor == some((1, 0)) # (the first place in sight: the first header)
    v = v.stepped(mvHeaderNext, (60, 5))
    check v.cursor == some((6, 0)) and v.at.top == 3
      # (four rows of text: its header, line 6, on the last)
    v = v.stepped(mvHeaderNext, (60, 5))
    check v.cursor == some((11, 0)) and v.at.top == 8
    v = v.stepped(mvHeaderNext, (60, 5))
    check v.cursor == some((11, 0))
    v = v.stepped(mvHeaderPrevious, (60, 5)).stepped(mvHeaderPrevious, (60, 5))
    check v.cursor == some((1, 0)) and v.at.top == 1

  test "Enter on a header folds its section, the cursor on its row; a step less, a step more":
    let t = sectioned()
    var v = t.viewOf(Position(top: 4), (6, 0)).stepped(mvEnter, (60, 8))
    check v.showing.choices.folds["efforts"] == fdFolded and v.at.top == 4 and
      v.cursor == some((6, 0)) # (efforts' header: line 6, row 2, still)
    v = t.viewOf(Position(top: 8), (11, 0)).stepped(mvShowLess, (60, 8))
      # (with no selected rows to show: all to folded)
    check toSeq(v.showing.choices.folds.values) == @[fdFolded, fdFolded, fdFolded]
    check v.showing.folded.lines.len == 9 and v.at.top == 2 and v.cursor == some((7, 0))
      # (zones' header would be on row 3, but the window goes no further than the end)
    v = v.stepped(mvShowMore, (60, 8))
    check toSeq(v.showing.choices.folds.values) == @[fdSelected, fdSelected, fdSelected] and
      v.cursor == some((11, 0)) # (with nothing to select, shown: `-`)
    check v.showing.folded.linesOf[v.at.top + 5].text == "- zones 12"
      # (zones' header was on row 5)

  test "folding all, a cursor in a section folded away goes to its header; Enter on a cell does nothing":
    let b = (textOf(@[plain(""), ~"<em b>"], 40) & listed(2, 40)).section(
      "b", @[1], heads = @[Headed(title: 0 .. 0)]
    )
    let t =
      textOf(@[plain(""), ~"<em a>"], 40).section(
        "a", @[1], heads = @[Headed(title: 0 .. 0)]
      ) & b
    let inRow = t.viewOf(cursor = (5, 1))
    check inRow.stepped(mvEnter, (40, 20)) == inRow
    let v = inRow.stepped(mvShowLess, (40, 20))
    check v.cursor == some((3, 0)) # (b's header)

  test "- and = fold the section the cursor is in, from a row too (the cursor to its header); above every section, nothing":
    let b = (textOf(@[plain(""), ~"<em b>"], 40) & listed(2, 40)).section(
      "b", @[1], heads = @[Headed(title: 0 .. 0)]
    )
    let a = textOf(@[plain(""), ~"<em a>"], 40).section(
        "a", @[1], heads = @[Headed(title: 0 .. 0)]
      )
    let t = textOf(@[plain("x".repeat(60))], 40) & a & b
      # (a line wider than the window, above every section, is a place)
    var v = t.viewOf(cursor = (6, 1)).stepped(mvSectionLess, (40, 20))
    check v.showing.choices.folds == {"b": fdFolded}.toTable and v.cursor == some(
      (4, 0)
    ) # (b's header; a as it was)
    v = v.stepped(mvSectionMore, (40, 20))
    check v.showing.choices.folds == {"b": fdSelected}.toTable and
      v.cursor == some((4, 0)) # (with nothing to select, shown: `-`)
    let above = t.viewOf(cursor = (0, 0))
    check above.stepped(mvSectionLess, (40, 20)) == above

  test "a text with no places (blank lines) has no cursor, nothing to fold, and the arrows scroll":
    let t = textOf(blanks(20), 40)
    let v = t.viewOf(Position(top: 3))
    check v.stepped(mvEnter, (40, 10)) == v
    check v.stepped(mvCellDown, (40, 10)).at.top == 4
    check v.stepped(mvCellDown, (40, 10)).cursor.isNone
    check t.folded(Choices(), room(unbounded)).linesOf == t.linesOf

suite "window: the cursor in a table":
  test "it opens on the first place in sight; the arrows move it a cell, stopping at the ends of a row":
    let t = listed(30, 40)
    var v = opened(t.fixed, Choices(), (40, 6))
    check v.cursor == some((0, 0)) # (the headings)
    v = v.stepped(mvCellDown, (40, 6)).stepped(mvCellRight, (40, 6))
    check v.cursor == some((1, 1))
    check v.stepped(mvCellRight, (40, 6)).stepped(mvCellRight, (40, 6)).cursor ==
      some((1, 2)) # (the last column: it stops)
    check v.stepped(mvCellLeft, (40, 6)).stepped(mvCellLeft, (40, 6)).cursor ==
      some((1, 0))

  test "down past the bottom the window follows; up from the first row under the headings, a row up":
    let t = listed(30, 40)
    var v = t.viewOf(cursor = (4, 1)).stepped(mvCellDown, (40, 6))
    check v.cursor == some((5, 1)) and v.at.top == 1
      # (the headings held over row 1, then rows 2 to 5)
    v = t.viewOf(Position(top: 1), (2, 1)).stepped(mvCellUp, (40, 6))
    check v.cursor == some((1, 1)) and v.at.top == 0

  test "down from the headings held at the top, to the first row shown":
    let t = listed(30, 40)
    let v = t.viewOf(Position(top: 9), (0, 1)).stepped(mvCellDown, (40, 6))
    check v.cursor == some((10, 1)) and v.at.top == 9

  test "the other keys scroll, and the cursor is pushed by the edge to the first row in sight, not the headings":
    let t = listed(30, 40)
    let v = t.viewOf(cursor = (1, 2)).stepped(mvPageDown, (40, 6))
    check v.at.top == 3 and v.cursor == some((4, 2))
    let up = t.viewOf(Position(top: 9), (13, 0)).stepped(mvLineUp, (40, 6))
    check up.cursor == some((12, 0)) # (the last row in sight)

  test "over lines with no place on them (blank), the arrows scroll a line at a time":
    let t = listed(1, 40) & textOf(blanks(10), 40) & listed(1, 40)
    var v = t.viewOf(cursor = (1, 0))
    v = v.stepped(mvCellDown, (40, 6))
    check v.cursor == some((1, 0)) and v.at.top == 1 # (the next place, line 12, is far)
    for k in 1 .. 7:
      v = v.stepped(mvCellDown, (40, 6))
    check v.cursor == some((12, 0))

  func twoTables(): Laid =
    ## A table of three columns, then a section whose header is one place and whose table has three columns of
    ## other widths: its second wide, under the first table's third.
    let second = grid(
      @["a", "a long second column", "c"], @[row(@[plain("1"), plain("2"), plain("3")])]
    )
    listed(2, 40) &
      (
        textOf(@[plain(""), ~"<em b>"], 40) &
        tableOf(ruledRows(second, room(unbounded)), 40)
      ).section("b", @[1], heads = @[Headed(title: 0 .. 0)])

  test "up and down, the cursor keeps where it wants to be: past a header, back to the right in the next table":
    let t = twoTables()
    var v = t.viewOf(cursor = (2, 2)) # (the last row's `from`)
    v = v.stepped(mvCellDown, (40, 20))
    check v.cursor == some((4, 0)) # (the header: its one place)
    v = v.stepped(mvCellDown, (40, 20))
    check v.cursor == some((5, 1))
      # (the heading under the first table's `from`: the wide second, not the third by number)
    v = v.stepped(mvCellUp, (40, 20)).stepped(mvCellUp, (40, 20))
    check v.cursor == some((2, 2)) # (and back up to where it came from)

  test "a move along a row, or to a header, makes where the cursor is where it wants to be":
    let t = twoTables()
    var v = t.viewOf(cursor = (2, 2)).stepped(mvCellDown, (40, 20))
    check v.goal.isSome
    v = v.stepped(mvCellUp, (40, 20)).stepped(mvCellLeft, (40, 20))
    check v.cursor == some((2, 1)) and v.goal.isNone
    check t.viewOf(cursor = (2, 2)).stepped(mvHeaderNext, (40, 20)).goal.isNone

  test "pushed to another line by the window's edge, the cursor keeps where it wants to be":
    let t = listed(30, 40)
    var v = t.viewOf(cursor = (1, 2)).stepped(mvCellDown, (40, 6))
    check v.goal.isSome
    let want = v.goal
    v = v.stepped(mvPageDown, (40, 6))
    check v.cursor.get.column == 2 and v.goal == want

  test "sideways, the window follows the cursor, its cell in sight with room for its marks":
    let t = listed(1, 20, from0 = "a long way from anywhere at all")
    let v = t.viewOf(cursor = (1, 0)).stepped(mvCellRight, (20, 4)).stepped(
        mvCellRight, (20, 4)
      )
    check v.cursor == some((1, 2)) and v.at.leftOf(0) > 0
    check "a long" in page(t, v.at, Around(), (20, 4), keys = false, v.cursor)[1].text
      # (wider than the window: its start)

  test "in colour the cursor's cell is in `cursor`; without, in brackets, nothing moved":
    let coloured = listed(2, 40)
    let p = page(coloured, Position(), Around(), (40, 6), keys = false, some((1, 1)))
    check p[1].filterIt(styleName"cursor" in it.styles).mapIt(it.text).join == "row 1"
    let r = room(40, dwPlain)
    let plain = listed(2, r)
    let marked =
      page(plain, Position(), Around(), r.high(6), keys = false, some((1, 1)))[1]
    let bare = page(plain, Position(), Around(), r.high(6), keys = false)[1]
    check "[row 1]" in marked.text and marked.width == bare.width
    check marked.text.replace("[", " ").replace("]", " ") == bare.text
    let first =
      page(plain, Position(), Around(), r.high(6), keys = false, some((1, 0)))[1]
    check first.text.startsWith(" [2026-01-01]")

  test "painted as markup, the page names the window's styles: the cursor over its cell, as in colour":
    let markup = Paint(painting: pnMarkup)
    var v = opened(listed(2, 60).fixed, Choices(), (60, 6))
      .stepped(mvCellDown, (60, 6))
      .stepped(mvCellRight, (60, 6))
    let row = window.page(v.showing, v.at, Around(), (60, 6), false, v.cursor)[1]
    check painted(@[row], markup, 60)[0].startsWith(
      "<alt 2026-01-01<fill     ><cursor row 1><fill     >from some"
    ) # (cut at the edge: the markup is longer than the line)
    let t = textOf(@[plain(""), ~"<em efforts> 4: no medals"], 60).section(
        "efforts", @[1], heads = @[Headed(title: 0 .. 0)]
      )
    v = opened(t.fixed, Choices(), (60, 6))
    let header = window.page(v.showing, v.at, Around(), (60, 6), false, v.cursor)[1]
    check painted(@[header], markup, 60)[0] ==
      "<cursor <fold -> <em efforts>> 4: no medals"

  test "painted as markup, a line is cut at the window's edge":
    let markup = Paint(painting: pnMarkup)
    let v = opened(listed(2, 30, "somewhere far").fixed, Choices(), (30, 6))
    let lines = window.page(v.showing, v.at, Around(), (30, 6), false, v.cursor)
    check painted(lines, markup, 30).allIt(it.columns <= 30)
    check painted(lines, Paint(painting: pnColour), 30) ==
      painted(lines, Paint(painting: pnColour), 1000)
      # (in colour, what is laid out fits)

  test "without colour, a header's cursor is in brackets, with room for the `]`":
    let r = room(60, dwPlain)
    let tp = textOf(@[plain(""), ~"<em efforts> 4: no medals"], r).section(
        "efforts", @[1], heads = @[Headed(title: 0 .. 0)]
      )
    let v = opened(tp.fixed, Choices(), r.high(6))
    check window.page(v.showing, v.at, Around(), r.high(6), false, v.cursor)[1].text.strip ==
      "[- efforts] 4: no medals"
    check v.showing.folded.lines[1].line.filterIt(styleName"fold" in it.styles).mapIt(
      it.text
    ) == @["-"]

suite "pager: a result listed, in the window":
  test "what is said before and after wrapped to the room; the table at its natural width, its headings staying":
    let l = Tabled(
      before: @[plain("a note before the table, long enough to wrap")],
      table: ruledRows(
        grid(@["name", "from"], @[row(@[plain("a"), plain("x".repeat(50))])]),
        room(30).boundless,
      ),
      after: @[plain("and after")],
      last: none(Line),
    )
    let t = laidOf(l, 30)
    check t.linesOf.texts[0 .. 1] == @[
      "a note before the table, long", "enough to wrap"
    ]
    check t.linesOf[3].width == "name ".len + 50
      # (the row whole: nothing wrapped, its gap squeezed)
    check t.heading[3] == some(2) and t.linesOf[^1].text == "and after"
    check t.frozen[3] == "name ".len

  test "printed, it is what a window as large as the text shows: nothing wrapped, nothing widened":
    let l = Tabled(
      before: @[plain("a note before the table, long enough to wrap"), ~"a<fill>b"],
      table: ruledRows(
        grid(@["name", "n"], @[row(@[plain("a"), plain("1")])]), room(30).boundless
      ),
      last: none(Line),
    )
    check laidOf(l, room(30).boundless).whole.texts ==
      @["a note before the table, long enough to wrap", "a b", "name  n", "a     1"]

suite "screen: a page drawn over the screen":
  test "from the top-left, each line cleared to its end, the rows below cleared, and no new line after the last":
    check frameOf(@["a", "b"]) == "\e[H" & "a\e[K\nb\e[K" & "\e[J"
    check "\e[2J" notin frameOf(@["a"])
      # (never the whole screen: some terminals keep it)
    let bg = "\e[48;2;16;32;48m"
    check frameOf(@["a", "b"], bg) ==
      "\e[H" & "a" & bg & "\e[K\e[0m\nb" & bg & "\e[K\e[0m" & bg & "\e[J\e[0m"
      # (cleared in the theme's background: the rest of each row, and the rows below)

suite "window: opening a thing":
  func climbs(n: int, room: Room, sorts = none(TableSorts)): Laid =
    ## A table of `n` climbs ("2026-01-01  row k  from ..."), its rows' things named in its second column.
    var table = grid(@["start", "what", "from"])
    for k in 1 .. n:
      table.rows.add row(
        @[plain("2026-01-01"), plain("row " & $k), plain("from somewhere")],
        id = some(int64(k * 10)),
      )
    let rows = ruledRows(table, room.boundless)
    tableOf(rows, room, some(Things(subject: "climbs", column: 1)), sorts)

  let sorting = some(
    TableSorts(
      name: "efforts/climbs",
      columns: @[
        SortColumn(column: 1, key: some("name")),
        SortColumn(column: 0, key: none(string)),
      ],
    )
  ) # (the name by a key of climbs; the start by none)

  test "Enter on a thing's name opens that thing; elsewhere nothing":
    let t = climbs(3, 40)
    let named = t.viewOf(cursor = (2, 1))
    check named.opening.map(o => o.thing) == some(Thing(subject: "climbs", id: 20))
    check t.viewOf(cursor = (2, 0)).opening.isNone # (not its name)
    check t.viewOf(cursor = (0, 1)).opening.isNone # (the headings)
    check named.stepped(mvEnter, (40, 10)) == named
      # (the window leaves it to what shows the text: `pager.browse`)

  test "among the selection if its section shows the selected (`o`), among all if it shows all (`-`) or has none":
    func on(t: Laid, folds: Choices): Opening =
      var v = opened(t.fixed, folds, (60, 1000))
      v.cursor = some((2, 1))
      v.opening.get

    let inSection = climbs(3, 40).section("climbs", @[0], selectable = true)
    check not inSection.on(Choices()).all # (a section opens on the selected)
    check inSection.on(Choices(all: true)).all # (the text of `--all`: on all)
    check inSection.on(Choices(folds: {"climbs": fdAll}.toTable)).all
    check not inSection.on(Choices(all: true, folds: {"climbs": fdSelected}.toTable)).all
    check climbs(3, 40).on(Choices()).all # (no section: every row is shown)

  test "a thing's name is in `jump`: in colour its cell, named as markup, without colour nothing":
    let p = page(climbs(2, 40), Position(), Around(), (40, 6), keys = false)
    check p[1].filterIt(styleName"jump" in it.styles).mapIt(it.text).join == "row 1"
    check p[0].allIt(styleName"jump" notin it.styles) # (the headings open nothing)
    let v = opened(climbs(2, 60).fixed, Choices(), (60, 6))
    check painted(
      window.page(v.showing, v.at, Around(), (60, 6), false),
      Paint(painting: pnMarkup),
      60,
    )[1].startsWith("<alt 2026-01-01<fill     ><jump row 1><fill     >from some")
    let r = room(40, dwPlain)
    check page(climbs(2, r), Position(), Around(), r.high(6), keys = false)[1].text ==
      page(listed(2, r), Position(), Around(), r.high(6), keys = false)[1].text

  test "the status line starts with the path; the keys say Enter opens and Esc goes back where they do":
    let s = page(
      climbs(2, 60),
      Position(),
      Around(path: @["activities", "climbs"]),
      (60, 6),
      keys = false,
    )[^1]
    check s.text.startsWith("activities › climbs · ")
    check "Enter on a name: open it, on a heading or under it: sort by it" in
      keysLine(false, false, opening = true).text
    check "Esc ⌫: back · q: quit" in keysLine(false, false, back = true).text
    check "q Esc: quit" in keysLine(false, false).text

  test "a heading that sorts is in `sort`, its cell; others not":
    let p = page(climbs(2, 40, sorting), Position(), Around(), (40, 6), keys = false)
    check p[0].filterIt(styleName"sort" in it.styles).mapIt(it.text.strip) ==
      @["start", "what"]

  test "Enter on a heading that sorts sorts its table by it, the better first; again, the worse; elsewhere it does not":
    let t = climbs(3, 40, sorting)
    var v = t.viewOf(cursor = (0, 1))
    v = v.stepped(mvEnter, (40, 10))
    check v.showing.choices.sorted["efforts/climbs"] == (column: 1, reversed: false)
    check v.cursor == some((line: 0, column: 1)) # (the cursor stays on it)
    v = v.stepped(mvEnter, (40, 10))
    check v.showing.choices.sorted["efforts/climbs"] == (column: 1, reversed: true)
    v.cursor = some((line: 0, column: 0))
    check v.stepped(mvEnter, (40, 10)).showing.choices.sorted["efforts/climbs"] ==
      (column: 0, reversed: false) # (another heading: the better first)
    let other = t.viewOf(cursor = (0, 2)) # (`from` does not sort)
    check other.stepped(mvEnter, (40, 10)).showing.choices.sorted.len == 0

  test "a name opens with its table's order if that is by a key of its subject, not otherwise":
    let t = climbs(3, 40, sorting)
    func at(v: View, line, column: int): View =
      result = v
      result.cursor = some((line, column))

    var v =
      t.viewOf(cursor = (0, 1)).stepped(mvEnter, (40, 10)).stepped(mvEnter, (40, 10))
    check v.at(1, 1).opening.get.sort == some((key: "name", reversed: true))
    v = v.at(0, 0).stepped(mvEnter, (40, 10)) # (by the start: no key)
    check v.at(1, 1).opening.get.sort.isNone
    check t.viewOf(cursor = (1, 1)).opening.get.sort.isNone # (its own order)

  test "in colour a heading that sorts is marked over its whole cell, padding too, as the cursor is":
    let rows = ruledRows(
      grid(@["what", "gain"], @[row(@[plain("a"), plain("+1,196m")], id = some(1'i64))]),
      room(unbounded),
    )
    let sorts =
      some(TableSorts(name: "t", columns: @[SortColumn(column: 1, key: some("gain"))]))
    let t = tableOf(rows, 40, some(Things(subject: "climbs", column: 0)), sorts)
    var v = t.viewOf(cursor = (0, 1))
    let p = page(v.showing, v.at, Around(), (40, 6), false, v.cursor)[0]
    let marked = p.spans.filterIt(styleName"sort" in it.styles).mapIt(it.text).join
    check marked.strip == "gain" and marked.len > "gain".len
      # (the padding before it too)
    check p.spans.filterIt(styleName"cursor" in it.styles).mapIt(it.text).join == marked

  test "Enter on a cell of a column that sorts sorts as on its heading, the cursor following its row; a name opens":
    let laid = proc(room: Room, choices: Choices): Laid =
      let worse = choices.sorted.getOrDefault("t").reversed
      let order = (if worse: @[3, 2, 1] else: @[1, 2, 3])
      var table = grid(@["what", "n"])
      for k in order:
        table.rows.add row(@[plain("row " & $k), plain($k)], id = some(int64(k)))
      tableOf(
        ruledRows(table, room.boundless),
        room,
        some(Things(subject: "climbs", column: 0)),
        some(
          TableSorts(name: "t", columns: @[SortColumn(column: 1, key: none(string))])
        ),
        some(order.mapIt(it - 1)), # (each row's place in its own order)
      )
    var v = opened(laid, Choices(), (40, 10))
    v.cursor = some((line: 1, column: 1)) # (row 1's `n`)
    v = v.stepped(mvEnter, (40, 10))
    check v.showing.choices.sorted["t"] == (column: 1, reversed: false)
    v = v.stepped(mvEnter, (40, 10)) # (the worse first: row 1 is last)
    check v.showing.choices.sorted["t"].reversed
    check v.cursor == some((line: 3, column: 1)) # (it followed its row)
    v.cursor = some((line: 3, column: 0)) # (its name)
    check v.stepped(mvEnter, (40, 10)).showing.choices.sorted["t"].reversed
      # (a name opens: it does not sort)

  test "the heading a table is sorted by is in `sorted` as well as `sort`, either way":
    let markup = Paint(painting: pnMarkup)
    var v = opened(climbs(2, 60, sorting).fixed, Choices(), (60, 6))
    v.cursor = some((line: 0, column: 0))
    v = v.stepped(mvEnter, (60, 6))
    let sorted = "<em <sorted <sort start     >><fill     ><sort what ><fill  "
      # (the heading's whole cell, padding too; cut at the window's edge)
    check painted(window.page(v.showing, v.at, Around(), (60, 6), false), markup, 60)[0] ==
      sorted
    v = v.stepped(mvEnter, (60, 6)) # (the other way: the same mark)
    check painted(window.page(v.showing, v.at, Around(), (60, 6), false), markup, 60)[0] ==
      sorted

suite "window: what is wider than the window":
  test "→ on a cell that goes on past the window scrolls through it, then stops at the line's end; ← comes back":
    let t = listed(1, 30, from0 = "a long way from anywhere at all, and further")
    var v = t.viewOf(cursor = (1, 2))
    v = v.stepped(mvCellRight, (30, 6))
    let first = v.at.leftOf(0)
    check first > 0 and v.cursor == some((line: 1, column: 2))
      # (the cell scrolled, the cursor on it)
    for _ in 1 .. 20:
      v = v.stepped(mvCellRight, (30, 6))
    let last = v.at.leftOf(0)
    check last > first and v.cursor == some((line: 1, column: 2))
    check v.stepped(mvCellRight, (30, 6)).at.leftOf(0) == last
      # (its end in sight: no further)
    for _ in 1 .. 20:
      v = v.stepped(mvCellLeft, (30, 6))
    check v.cursor.get.column < 2 # (back at its start, then the cell before)

  test "← into a cell wider than the window shows its end, where the cursor came in; → its start":
    let g = grid(
      @["a", "from", "z"],
      @[row(@["1", "a long way from anywhere at all, and further", "end"])],
    )
    let t = tableOf(ruledRows(g, room(unbounded)), 30)
    var v = t.viewOf(cursor = (1, 0)).stepped(mvCellRight, (30, 6))
    check "a long" in page(t, v.at, Around(), (30, 6), keys = false, v.cursor)[1].text
    while v.cursor.get.column < 2:
      v = v.stepped(mvCellRight, (30, 6))
    v = v.stepped(mvCellLeft, (30, 6))
    check v.cursor == some((line: 1, column: 1))
    let shown = page(t, v.at, Around(), (30, 6), keys = false, v.cursor)[1].text
    check "further" in shown and "a long" notin shown

  test "↓ into a cell wider than the window keeps where the cursor wants to be in sight, not the cell's start":
    let narrow = grid(@["a", "b", "c"], @[row(@["1", "y".repeat(40), "z"])])
    let wide = grid(@[row(@["1", "x".repeat(80)])]) # (no headings: ↓ goes to its row)
    let t =
      tableOf(ruledRows(narrow, room(unbounded)), 30) & textOf(@[plain("")], 30) &
      tableOf(ruledRows(wide, room(unbounded)), 30)
    var v = t.viewOf(cursor = (1, 0))
    while v.cursor.get.column < 2:
      v = v.stepped(mvCellRight, (30, 10))
    let left = v.at.leftOf(0)
    check left > 0 # (scrolled to `z`)
    v = v.stepped(mvCellDown, (30, 10))
    check v.cursor == some((line: 3, column: 1)) and v.at.leftOf(0) == left

  test "every line of text is a place of the cursor, whole: ↓ stops on one that fits, → scrolls through one that does not":
    let t =
      textOf(@[plain("a line that fits"), plain(""), plain("x".repeat(60))], 20) &
      listed(1, 20)
    var v = opened(t.fixed, Choices(), (20, 10))
    check v.cursor == some((line: 0, column: 0)) # (a line that fits is a place)
    v = v.stepped(mvCellDown, (20, 10))
    check v.cursor == some((line: 2, column: 0)) # (past the blank line: no place)
    check v.stepped(mvCellRight, (20, 10)).at.leftOf(0) > 0
    check v.stepped(mvCellDown, (20, 10)).cursor.get.line > 2 # (the table's)

  test "each section moves sideways on its own: the cursor's; text above them with the first":
    let long = plain("x".repeat(60))
    let t =
      textOf(@[], 40).titled(long, 40) & textOf(@[long], 40).section("a", @[0]) &
      textOf(@[long], 40).section("b", @[0])
    let on = t.viewOf(cursor = (2, 0)).stepped(mvRight, (40, 10))
    check on.at.lefts == @[0, sideways]
    let p = window.page(on.showing, on.at, Around(), (40, 10), false, on.cursor)
    check "‹" notin p[1].text and p[2].text.startsWith("‹")
    check "← →" in p[^1].text # (the cursor's section's)
    check t.viewOf(cursor = (1, 0)).stepped(mvRight, (40, 10)).at.lefts == @[
      sideways, 0
    ]

suite "window: when it is asked for":
  test "nch alone opens it unless --no-window; every other command only with --window":
    check asksWindow(wcDefault, byDefault = true)
    check not asksWindow(wcDefault, byDefault = false)
    for byDefault in [true, false]:
      check asksWindow(wcWindow, byDefault)
      check not asksWindow(wcNoWindow, byDefault)

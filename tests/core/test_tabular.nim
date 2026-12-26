import std/[sequtils, strutils, unicode, unittest]
import nimchoo/core/[columns, line, tabular, theme]
import ../support/[rooms, sources, styles]

func written(
    header: seq[string],
    rows: seq[seq[Line]],
    styles: seq[seq[StyleName]] = @[],
    same: seq[bool] = @[],
): Grid =
  ## The table (the tests write it from lists): its headings, then each row in its styles, in the group of the row
  ## above if it is `same`.
  result = grid(header)
  for k, r in rows:
    result.rows.add row(
      r, (if styles.len > 0: styles[k] else: @[]), same = same.len > 0 and same[k]
    )

func written(header: seq[string], rows: seq[seq[string]]): Grid =
  written(header, rows.mapIt(it.mapIt(plain(it))))

func ruledLines(
    header: seq[string], rows: seq[seq[string]], width: int, indent = 0
): seq[string] =
  ## The lined table of plain cells, as text.
  ruled(written(header, rows), width, indent, lined = true).mapIt(it.text)

suite "tables":
  test "unlined: the headings in em, two spaces between the columns, no lines and no rule":
    let ls = ruled(written(@["a", "bb", "c"], @[@["xxx", "1", "z"]]), 80)
    check ls.len == 2
    check ls.mapIt(it.text) == @["a    bb  c", "xxx   1  z"]
    check ls[0].allIt(styleName"em" in it.styles)
    check not ls.anyIt("│" in it.text or "─" in it.text)
  test "a name in Chinese or Korean is two columns a character: the lines between the columns stay lined up":
    let ls = ruledLines(
      @["name", "n"],
      @[@["北京", "1"], @["Ñuñoa", "2"], @["서울특별시", "3"]],
      80,
    )
    let at = ls[0].find("│")
    for l in ls:
      if "│" in l:
        check columns(l[0 ..< l.find("│")]) == columns(ls[0][0 ..< at])
  test "lines between the columns, a rule under the headings, crossed where they meet":
    let ls = ruledLines(@["a", "bb", "c"], @[@["xxx", "y", "z"]], 80)
    check ls ==
      @["a   │ bb │ c", "────┼────┼──", "xxx │ y  │ z"]

  test "the columns of numbers are aligned to the right, the last too":
    let r =
      ruledLines(@["name", "n", "what"], @[@["x", "7", "a"], @["y", "12", "b"]], 80)
    check r[2] == "x    │  7 │ a" and r[3] == "y    │ 12 │ b"
    let last = ruledLines(@["name", "n"], @[@["x", "7"], @["y", "12"]], 80)
    check last[2] == "x    │  7" and last[3] == "y    │ 12"

  test "a newline in the last cell starts a paragraph, under the same column; an empty cell leaves a row":
    let ls = ruledLines(@["a", "b"], @[@["x", "one\ntwo"], @["y", ""]], 80)
    check ls[2] == "x │ one" and ls[3] == "  │ two" and ls[4] == "y"
      # (an empty last cell: no line before it)

  test "the last column is wrapped to the width, never narrower than the minimum, and the rule is as wide as the table":
    let ls =
      ruledLines(@["a", "b"], @[@["x", "word ".repeat(30).strip]], 50, indent = 2)
    check ls.allIt(it.runeLen <= 50) and ls.len > 3
    check ls[1].runeLen == ls.mapIt(it.runeLen).max
    let narrow = ruledLines(@["a", "b"], @[@["x", "word ".repeat(30).strip]], 5)
    check narrow[2].runeLen >= minLastWidth

  test "the lines between the columns and the rule under the headings are in the line style; the spaces are not":
    let ls = ruled(written(@["a", "b"], @[@["x", "y"]]), 80, lined = true)
    for l in ls:
      for s in l:
        let lines =
          s.text.anyIt(it in "│─┼") or "─" in s.text or "│" in s.text
        check (styleName(lineStyle) in s.styles) == lines

suite "tables: units in the cells":
  test "a heading that names a unit after a slash is refused: the unit is in the cells":
    for h in [
      "distance/km", "gain/m", "gradient/%", "range/bpm", "max gap/s", "decay/d"
    ]:
      check unitInHeading(h)
    for h in ["distance", "cycling/road", "km", "/km", "a/b"]:
      check not unitInHeading(h)
    expect AssertionDefect:
      discard ruledLines(@["distance/km", "x"], @[@["5.5", "a"]], 80)
    check ruledLines(@["distance", "x"], @[@["5.5km", "a"]], 80)[2] == "   5.5km │ a"

suite "tables: cells in styles":
  test "a styled cell in a table: the text is that of the plain table, the style kept":
    let lines = ruled(
      written(@["a", "b"], @[@[plain("x"), @[span("go "), span("ff", "code")]]]),
      80,
      lined = true,
    )
    check lines.mapIt(it.text) ==
      @["a │ b", "──┼──────", "x │ go ff"]
    check span("ff", "alt", "code") in lines[2] # (the first row is in alt)

suite "tables: narrow columns":
  test "with narrow, the other columns wrap too, and a row is as tall as its tallest cell":
    let ls = ruled(
        written(@["", ""], @[@["defines extension points", "x"]]),
        80,
        narrow = 10,
        lined = true,
      )
      .mapIt(it.text)
    check ls == @["defines   │ x", "extension │", "points    │"]

suite "tables: the only tables":
  test "no other code lines up columns (with align, alignLeft or a run of spaces): every table is ruled":
    # (the exceptions: the two that make the tables, the log file's own format, a developer's timings, the diagram of
    # the layers, the calendar's grid and the profile of a ride (a margin as wide as their labels: pictures, not
    # tables), and a wide character cut at an edge
    # of the window, a space for each of its columns (`line.sliced`); the heart-rate zones' bars, spaces shaded (a
    # background); and padding a number with zeros, `align($m, 2,
    # '0')`, which is not a column)
    const allowed = [
      "core/tabular.nim", "library/args/usage.nim", "core/logfile.nim",
      "profiling/profiling.nim", "core/inventory.nim", "calendar/calendar.nim",
      "core/line.nim", "ff/zonesection.nim", "altitude/drawing.nim",
    ]
    var found: seq[string]
    for s in sources("src"):
      let path = s.path
      if allowed.anyIt(path.endsWith(it)):
        continue
      for i, l in s.text.splitLines.toSeq:
        if ("alignLeft(" in l or "align(" in l or "\" \".repeat(" in l) and
            ", '0')" notin l:
          found.add path & ":" & $(i + 1)
    check found.len == 0
    if found.len > 0:
      echo "columns lined up by hand (use core/tabular.nim): ", found.join(", ")

suite "tables: where room may be added":
  test "the spaces of each gap, and the rule's lines, are in fill; widened alike, the columns stay lined up":
    let headed = ruledRows(
      written(@["n", "k", "z"], @[@["a", "p", "x"], @["bb", "qq", ""]]),
      80,
      lined = true,
    )
    check headed.lines[0].line.countIt(fillStyle in it.styles.mapIt($it)) == 4
    check widened(headed.linesOf, 6).mapIt(it.text) ==
      @[
        "n    │   k   │  z", "─────┼───────┼───",
        "a    │   p   │  x", "bb   │   qq",
      ] # (6 columns more, shared among the four places of each line: 2, 2, 1, 1)

suite "tables: fitted to a window":
  func at(r: Ruled): seq[(int, int)] =
    ## Where the table's columns are, from their first column up to their last.
    r.columns.mapIt((it.first, it.last))

  let natural = ruledRows(
    written(@["n", "k", "z"], @[@["a", "1", "x"], @["bb", "22", ""]]),
    room(80).boundless,
  )

  test "laid out, a table says where its columns are, as drawn, padding too":
    check natural.linesOf.mapIt(it.text) == @["n    k  z", "a    1  x", "bb  22"]
    check natural.at == @[(0, 2), (4, 6), (8, 9)]
    let plain = ruledRows(
      written(@["n", "k"], @[@[plain("a"), plain("1")]], @[@[styleName"select"]]),
      room(80, dwPlain),
    )
    check plain.linesOf.mapIt(it.plainText) == @["  n  k", "* a  1"]
    check plain.at == @[(2, 3), (5, 6)] # (after the columns kept for `*` and `[`)

  test "in a window its gaps are a spring, shared out, the first a space more; its columns move with them":
    let wide = natural.fitted(room(13))
    check wide.linesOf.mapIt(it.text) == @["n      k    z", "a      1    x", "bb    22"]
    check wide.at == @[(0, 2), (6, 8), (12, 13)]
    let three = natural.fitted(room(12))
    check three.at == @[(0, 2), (6, 8), (11, 12)] # (3 more: 2 and 1)
    check natural.fitted(room(100)).at == wide.at # (`maxGap` at most)
    let squeezed = natural.fitted(room(7))
    check squeezed.linesOf.mapIt(it.text) == @["n   k z", "a   1 x", "bb 22"]
    check natural.fitted(room(3)).at == squeezed.at # (`minGap` at least)
    check natural.fitted(room(3, dwPlain)).at == natural.at
      # (without colour, `plainMinGap`: a `]` and a space)

suite "tables: alternate":
  test "with alternate, every other row is inside alt, all through, from the first (told from the headings)":
    let ls = ruled(
      written(
        @["", ""],
        @[@[plain("a"), @[span("one", "code")]], @[plain("b"), @[span("two", "code")]]],
      ),
      80,
      alternate = true,
      lined = true,
    )
    check ls[0].unfilled ==
      @[
        span("a ", "alt"),
        span("│", "alt", "hide"),
        span(" ", "alt"),
        span("one", "alt", "code"),
      ]
    check ls[1].unfilled ==
      @[span("b "), span("│", "hide"), span(" "), span("two", "code")]
  test "each band of rows alternates from its own first row: a selected row is always in the selection's colour":
    let rows = @["s1", "s2", "s3", "o1", "o2", "s4"].mapIt(@[plain(it), plain("x")])
    let sel = @[styleName"select"]
    let none = newSeq[StyleName]()
    let ls = ruledRows(
      written(@["", ""], rows, @[sel, sel, sel, none, none, sel]), 80, lined = true
    )
    check ls.lines.mapIt($it.line[0].styles) ==
      @[
        "@[alt, select]", "@[select]", "@[alt, select]", "@[alt]", "@[]",
        "@[alt, select]",
      ]
  test "with groups (same), every other group is inside alt, its rows alike":
    let rows = @["a1", "a2", "a3", "b1", "c1", "c2"].mapIt(@[plain(it), plain("x")])
    let ls = ruledRows(
      written(@["", ""], rows, same = @[false, true, true, false, false, true]),
      80,
      lined = true,
    )
    check ls.lines.mapIt($it.line[0].styles) ==
      @["@[alt]", "@[alt]", "@[alt]", "@[]", "@[alt]", "@[alt]"]
  test "a group's rows wrapped onto more lines are all shaded alike":
    let rows = @[
      @[plain("a"), plain("one two three four five six seven eight nine ten")],
      @[plain("b"), plain("x")],
    ]
    let ls = ruledRows(written(@["", ""], rows), 8, lined = true)
    check ls.lines.len > 2
    for l in ls.lines:
      check (styleName"alt" in l.line[0].styles) == (l.row == 0)

suite "tables: laid out as it is drawn":
  # (a code cell is drawn with its backticks where there is no colour, two columns wider than its text: the table is laid
  # out for that, and the columns line up in what is drawn, both ways)
  let rows = @[
    @[@[span("nch climbs", "code")], plain("x"), plain("one")],
    @[plain("ab"), @[span("--all", "code")], plain("two")],
    @[plain("a longer cell"), plain("y"), @[span("ends", "code"), span(" in code")]],
  ]
  proc columnsOf(text: string): seq[int] =
    ## where the lines between the columns are, in what is drawn
    var at = 0
    for r in text.runes:
      if r == "│".runeAt(0):
        result.add at
      inc at

  for drawing in [dwColour, dwPlain]:
    test "the lines between the columns are in one place in every row, " & $drawing:
      let ls = ruled(written(@["a", "b", "c"], rows), room(80, drawing), lined = true)
      let drawn = ls.mapIt(it.drawnText(drawing))
      let first = columnsOf(drawn[0])
      check first.len == 2
      for d in drawn:
        if "│" in d:
          check columnsOf(d) == first
      check drawn.anyIt("`nch climbs`" in it) == (drawing == dwPlain)

  test "the last column is wrapped to the room as it is drawn":
    let long = @[
      span("see "),
      span("nch activities --select", "code"),
      span(" and then a few more words"),
    ]
    for drawing in [dwColour, dwPlain]:
      for l in ruled(
        written(@["a", "b"], @[@[plain("x"), long]]), room(30, drawing), lined = true
      ):
        check l.drawnWidth(drawing) <= max(30, minLastWidth + 4)

func texts(ls: seq[Line]): seq[string] =
  ls.mapIt(it.text)

suite "tables: a grid":
  test "a table without headings shows none":
    let g = grid(@[row(@["a", "1"]), row(@["b", "2"])])
    check g.headings.texts == @["", ""]
    check ruled(g, room(80)).texts == @["a  1", "b  2"]
  test "a row in the group of the row above is shaded as one with it":
    let g = grid(
      @[row(@["a", "1"]), row(@[plain("a"), plain("2")], same = true), row(@["b", "3"])]
    )
    check ruled(g, room(80)).mapIt(styleName"alt" in it[0].styles) ==
      @[true, true, false]
  test "a row of another width than the headings is a bug":
    expect AssertionDefect:
      discard ruled(grid(@["a", "b"], @[row(@["x"])]), room(80))
  test "a cell is laid out as it is given: spaces in a style are what it shows (a shaded bar)":
    let bar = Span(text: "   ", styles: shaded("hrzone", 0.5))
    let ls =
      ruled(grid(@["z", "", "n"], @[row(@[plain("Z1"), @[bar], plain("3")])]), room(80))
    check Span(text: bar.text, styles: @[styleName"alt"] & bar.styles) in ls[1]
      # (in its row's alt, the first row's)
  test "the columns of numbers are to the right, with nothing said":
    let ls = ruled(
      written(@["name", "n", "what"], @[@["x", "7", "a"], @["y", "12", "b"]]), room(80)
    )
    check ls.texts == @["name   n  what", "x      7  a", "y     12  b"]

suite "tables: painted as markup":
  let markup = Paint(painting: pnMarkup)
  let sel = @[styleName"select"]
  let lines = written(
    @["a", "b"],
    @[@["x", "1"], @["y", "22"], @["z", "3"], @["w", "4"]].mapIt(it.mapIt(plain(it))),
    @[@[], @[], sel, sel],
  )

  test "a table painted as markup is laid out as in colour, and names its styles: `em`, `alt`, `fill`":
    let painted = ruled(lines, room(80)).mapIt(render(it, markup))
    check painted ==
      @[
        "<em a<fill   > b>", "<alt x<fill   > 1>", "y<fill   >22",
        "<alt <select z<fill   > 3>>", "<select w<fill   > 4>",
      ]

  test "every style a line is drawn in, in colour, is named when it is painted as markup":
    for lined in [false, true]:
      for l in ruled(lines, room(80), lined = lined):
        let named = render(l, markup)
        for s in asDrawn(l, pnMarkup.drawing).spans:
          for st in s.styles:
            check ("<" & $st) in named

suite "tables: columns of numbers":
  test "numbers as the program writes them: signs, commas, decimals, durations, counts":
    for t in [
      "5.5", "+1,211", "-3", "1,234.5", "12,345,678", "4h41m", "22m00s", "90s",
      "1:02:03", "47:28", "42 of 43", "2/107", "5.5km", "7.4%", "+89m", "1m00s 2m00s",
      "<1%", ">99%",
    ]:
      check t.isNumber
    for t in [
      "", "HC", "1.", ".5", ",5", "1.km", "Farellones", "33:28 2021-02-25", "a of b",
      "81,89,93,100%", "1,23", "1234,567", "12,", "<", "<%",
    ]:
      check not t.isNumber
  test "a number with its unit is a number of a column (the unit is in the cell); a word is not":
    let rows = @[
      @["14.5km", "+1052m", "7.2%", "HC", "162..186bpm", "Ride"],
      @["5.9km", "+409m", "6.9%", "2", "..105bpm", "Run"],
    ].mapIt(it.mapIt(plain(it)))
    check numberColumns(rows) == @[0, 1, 2]
    check not isNumber("km") and not isNumber("5.5kmhs") and isNumber("1,234.6km")
  test "a column is right-aligned when its cells are all numbers (empty cells and dashes aside; one at least)":
    let rows = @[
      @[plain("a"), plain("5.5"), plain("-"), plain(""), plain("HC"), plain("-")],
      @[plain("b"), plain("12.0"), plain("3"), plain(""), plain("4"), plain("-")],
    ]
    check numberColumns(rows) == @[1, 2]
    check numberColumns(@[]).len == 0
  test "numbers that are each followed by what qualifies them line up; some of them alone do not":
    let rows = @[
      @[plain("+1,047m·Hcat"), plain("+80m·4cat"), plain("a·b")],
      @[plain("+80m·4cat"), plain("10km"), plain("c·d")],
    ]
    check numberColumns(rows) == @[0]
    check numberColumns(
      @[@[plain("1h39m26s@8.7kmh")], @[plain("54m10s@10.2kmh")], @[plain("-")]]
    ) == @[0]
  test "any column of numbers is right-aligned, however many columns come before it":
    let cells = toSeq(1 .. 40).mapIt(plain("w" & $it)) & @[plain("12.5")]
    check numberColumns(@[cells]) == @[40]

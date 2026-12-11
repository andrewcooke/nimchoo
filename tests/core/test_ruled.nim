import std/[sequtils, strutils, unicode, unittest]
import nimchoo/core/[columns, line, ruled]
import ../support/[rooms, sources, styles]

func ruledLines(
    header: seq[string],
    rows: seq[seq[string]],
    width: int,
    indent = 0,
    right: set[0 .. 31] = {},
): seq[string] =
  ## The table of plain cells, as text.
  ruled(header, rows.mapIt(it.mapIt(plain(it))), width, indent, right).mapIt(it.text)

suite "ruled tables":
  test "unlined: the headings in em, two spaces between the columns, no lines and no rule":
    let ls = ruledRows(
        @["a", "bb", "c"].mapIt(plain(it)),
        @[@[plain("xxx"), plain("1"), plain("z")]],
        Room(columns: 80),
        right = {1},
        lined = false,
      )
      .mapIt(it.line)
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

  test "columns in right are aligned to the right":
    let ls = ruledLines(@["name", "n"], @[@["x", "7"], @["y", "12"]], 80, right = {})
    check ls[2] == "x    │ 7"
    let r = ruledLines(
      @["name", "n", "what"], @[@["x", "7", "a"], @["y", "12", "b"]], 80, right = {1}
    )
    check r[2] == "x    │  7 │ a" and r[3] == "y    │ 12 │ b"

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

suite "ruled tables: units in the headings":
  test "a number with its unit is refused in a column of numbers; durations and sizes carry theirs":
    for cell in ["5.5km", "+89m", "7.4%", "21.8kmh", "154bpm", "-3m"]:
      check unitInCell(cell)
    for cell in [
      "5.5", "+89", "4h41m", "22m00s", "90s", "12.3MB", "1 of 3", "-", "km", "Ride 5km"
    ]:
      check not unitInCell(cell)
    expect AssertionDefect:
      discard ruledLines(@["distance", "x"], @[@["5.5km", "a"]], 80, right = {0})
    check ruledLines(@["distance/km", "x"], @[@["5.5", "a"]], 80, right = {0})[2] ==
      "        5.5 │ a"
    check ruledLines(@["name", "x"], @[@["100km", "a"]], 80)[2] == "100km │ a"
      # (a column of text says what it holds: a tag may be "100km")

suite "ruled tables: cells in styles":
  test "a styled cell in a table: the text is that of the plain table, the style kept":
    let lines =
      ruled(@["a", "b"], @[@[plain("x"), @[span("go "), span("ff", "code")]]], 80)
    check lines.mapIt(it.text) ==
      @["a │ b", "──┼──────", "x │ go ff"]
    check span("ff", "code") in lines[2]

suite "ruled tables: narrow columns":
  test "with narrow, the other columns wrap too, and a row is as tall as its tallest cell":
    let ls = ruled(@["", ""], @[@["defines extension points", "x"]], 80, narrow = 10)
      .mapIt(it.text)
    check ls == @["defines   │ x", "extension │", "points    │"]

suite "ruled tables: the only tables":
  test "no other code lines up columns (with align, alignLeft or a run of spaces): every table is ruled":
    # (the exceptions: the two that make the tables, the log file's own format, a developer's timings, the diagram of
    # the layers, the calendar's grid (a margin as wide as its labels, not a table), and a wide character cut at an edge
    # of the window, a space for each of its columns (`line.sliced`); and padding a number with zeros, `align($m, 2,
    # '0')`, which is not a column)
    const allowed = [
      "core/ruled.nim", "library/args/usage.nim", "core/logfile.nim",
      "profiling/profiling.nim", "core/inventory.nim", "calendar/calendar.nim",
      "core/line.nim",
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
      echo "columns lined up by hand (use core/ruled.nim): ", found.join(", ")

suite "ruled tables: compact":
  test "no headings, a space between the columns, lined up, numbers to the right":
    let ls = ruledRows(
      newSeq[Line](3),
      @[@["Farellones", "HC", "1/11"], @["Cuesta", "3", "12/40"]].mapIt(
        it.mapIt(plain(it))
      ),
      Room(columns: 80),
      right = {2},
      compact = true,
    )
    check ls.mapIt(it.line.text) == @["Farellones HC  1/11", "Cuesta     3  12/40"]

suite "ruled tables: where room may be added":
  test "the spaces of each gap, and the rule's lines, are in fill; widened alike, the columns stay lined up":
    let rows = @[@["a", "1", "x"], @["bb", "22", ""]].mapIt(it.mapIt(plain(it)))
    let headed = ruledRows(@["n", "k", "z"].mapIt(plain(it)), rows, Room(columns: 80))
    check headed[0].line.countIt(fillStyle in it.styles.mapIt($it)) == 4
    check widened(headed.mapIt(it.line), 6).mapIt(it.text) ==
      @[
        "n    │   k   │  z", "─────┼───────┼───",
        "a    │   1   │  x", "bb   │   22",
      ] # (6 columns more, shared among the four places of each line: 2, 2, 1, 1)
    let compact =
      ruledRows(newSeq[Line](3), rows, Room(columns: 80), right = {1}, compact = true)
    check widened(compact.mapIt(it.line), 3).mapIt(it.text) == @[
      "a     1  x", "bb   22"
    ]

suite "ruled tables: alternate":
  test "with alternate, every other row is inside alt, all through":
    let ls = ruled(
      @["", ""],
      @[@[plain("a"), @[span("one", "code")]], @[plain("b"), @[span("two", "code")]]],
      80,
      alternate = true,
    )
    check ls[0].unfilled == @[span("a │ "), span("one", "code")]
    check ls[1].unfilled == @[span("b │ ", "alt"), span("two", "alt", "code")]
  test "each band of rows alternates from its own first row: a selected row is always in the selection's colour":
    let rows = @["s1", "s2", "s3", "o1", "o2", "s4"].mapIt(@[plain(it), plain("x")])
    let sel = @[styleName"select"]
    let none = newSeq[StyleName]()
    let ls = ruledRows(
      newSeq[string](2),
      rows,
      Room(columns: 80),
      rowStyles = @[sel, sel, sel, none, none, sel],
    )
    check ls.mapIt($it.line[0].styles) ==
      @["@[select]", "@[alt, select]", "@[select]", "@[]", "@[alt]", "@[select]"]
  test "with groups, every other group is inside alt, its rows alike":
    let rows = @["a1", "a2", "a3", "b1", "c1", "c2"].mapIt(@[plain(it), plain("x")])
    let ls = ruledRows(
      newSeq[string](2), rows, Room(columns: 80), groups = @[0, 0, 0, 1, 2, 2]
    )
    check ls.mapIt($it.line[0].styles) == @["@[]", "@[]", "@[]", "@[alt]", "@[]", "@[]"]
  test "a group's rows wrapped onto more lines are all shaded alike":
    let rows = @[
      @[plain("a"), plain("one two three four five six seven eight nine ten")],
      @[plain("b"), plain("x")],
    ]
    let ls = ruledRows(newSeq[string](2), rows, Room(columns: 8), groups = @[0, 1])
    check ls.len > 2
    for l in ls:
      check (styleName"alt" in l.line[0].styles) == (l.row == 1)

suite "ruled: laid out as it is drawn":
  # (a code cell is drawn with its backticks where there is no colour, two columns wider than its text: the table is laid
  # out for that, and the columns line up in what is drawn, both ways; 2026-11-30)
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

  for marked in [false, true]:
    test "the lines between the columns are in one place in every row, " &
      (if marked: "without" else: "with") & " colour":
      let ls = ruled(@["a", "b", "c"], rows, room(80, marked))
      let drawn = ls.mapIt(it.drawnText(marked))
      let first = columnsOf(drawn[0])
      check first.len == 2
      for d in drawn:
        if "│" in d:
          check columnsOf(d) == first
      check drawn.anyIt("`nch climbs`" in it) == marked

  test "the last column is wrapped to the room as it is drawn":
    let long = @[
      span("see "),
      span("nch activities --select", "code"),
      span(" and then a few more words"),
    ]
    for marked in [false, true]:
      for l in ruled(@["a", "b"], @[@[plain("x"), long]], room(30, marked)):
        check l.drawnWidth(marked) <= max(30, minLastWidth + 4)

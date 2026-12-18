## Tables, as the program shows them.  What a command shows as its result (`nch activities`' list, the summary's
## sections, `nch packages`, `nch db`) is an *unlined* table: its headings in `em`, two spaces between its columns, and no
## lines and no rule, the alternating rows telling them apart:
##
##     start             sport    distance  active  from
##     2026-12-08 07:37  cycling      63.7km   3h07m  Providencia / loop via Piedra Roja
##
## The help (the usages) asks for lines between the columns and a rule under the headings (`lined`):
##
##     subject    │ what is marked
##     ───────────┼───────────────────────────────
##     activities │ a day is marked when ...
##
## The lines are box-drawing characters in `line.lineStyle`.  A cell
## is a styled line (`line.nim`: a command's name in `code`), wrapped by words like text.
##
## A table is written as markup, as any other text (`markup.nim`): its headings `<th a | b>` and a row `<tr x | y>`, the
## styles round a row its own (`<select <tr ...>>`), a row in `same` in the group of the row above (shaded as one), and
## the columns whose cells are all numbers aligned to the right without being asked (`numberColumns`).  What is not
## the table's but the place's (lines or not, an indent, a narrow first column) is said where it is laid out.
## Pure: the room to lay out in is given (`line.Room`: how wide, and whether literal text is drawn with backticks there).

import std/[math, options, sequtils, strutils]
import ./line

{.push raises: [].}

const minLastWidth* = 30
  ## the last column is never narrower than this, however narrow the width

const
  printGap* = 2
    ## the spaces between the columns of a table (not lined) as it is printed (`ruled`)
  minGap* = 1
    ## the fewest a window shows in colour: a table narrower than its window is never squeezed further, but scrolls
  plainMinGap* = 2
    ## the fewest a window shows without colour, where the cursor's cell has a `]` in the gap after it, and a space
    ## must still part it from the next cell
  plainLead* = 2
    ## without colour, the columns before every row of a table (not lined): the selection's `*` (or a space), then the
    ## window cursor's `[` before the first column
  maxGap* = 4
    ## the most a window shows: a table in a wide window grows no more, so that it does not look skeletal

func rowIndent*(drawing: Drawing): Line =
  ## What goes before a line of text for it to line up with the rows of a table (not lined) drawn the same way: without
  ## colour, `plainLead` spaces; otherwise nothing.
  if drawing == dwPlain:
    @[span(" ".repeat(plainLead))]
  else:
    @[]

const units = ["kmh", "km", "m", "%", "bpm", "W", "s", "d", "h"]
  ## the units a number may carry: in its cell ("63.7km"), never in its heading ("distance/km")

func unitInHeading*(heading: string): bool =
  ## Whether a heading names a unit after a slash ("distance/km"): the unit belongs in the cells.
  let k = heading.rfind('/')
  k > 0 and heading[k + 1 ..^ 1] in units

type RuledLine* = tuple[row: int, line: Line]
  ## a line of a table and the row it shows (-1: the headings or the rule under them)

type ColumnAt* = tuple[first, last: int]
  ## the columns, as drawn, that a column of a table takes: from `first` up to `last`, its padding too

type
  Row* = object ## a row of a table
    cells*: seq[Line]
      ## one for each column, each a styled line (a command's name in `code`)
    styles*: seq[StyleName]
      ## round the whole row, the gaps between its cells too (the selection: one band)
    same*: bool
      ## in the group of the row above (the rides that overlap, the near copies of a climb): shaded as one with it
    id*: Option[int64]
      ## the thing it shows, for what shows the table to act on (the window opens it); internal, never shown

  Grid* = object
    ## a table as it is given, to be laid out (`ruledRows`): its headings and its rows, each row as many cells as there
    ## are headings
    headings*: seq[Line]
      ## of each column; all empty: a table without headings (a list of labels and values)
    rows*: seq[Row]

func row*(
    cells: seq[Line], styles: seq[StyleName] = @[], same = false, id = none(int64)
): Row =
  ## A row of the cells, in `styles`.
  Row(cells: cells, styles: styles, same: same, id: id)

func row*(cells: seq[string]): Row =
  ## A row of plain cells.
  row(cells.mapIt(plain(it)))

func grid*(headings: seq[Line], rows: seq[Row] = @[]): Grid =
  ## A table of the headings and rows.
  Grid(headings: headings, rows: rows)

func grid*(headings: seq[string], rows: seq[Row] = @[]): Grid =
  ## A table of plain headings and the rows.
  grid(headings.mapIt(plain(it)), rows)

# A table written as markup.

func has(line: Line, style: string): bool =
  line.anyIt(anyStyle(style) in it.styles)

func isTableLine*(line: Line): bool =
  ## Whether the line is a table's headings or a row (`<th ...>`, `<tr ...>`).
  line.has(headingsStyle) or line.has(rowStyle)

func cellsIn(
    line: Line, style: string
): tuple[cells: seq[Line], outer: seq[StyleName]] =
  ## The cells of a `th` or `tr` line, and the styles round it (`<select <tr ...>>`); in each cell the styles inside it.
  ## A table's line is all row: text outside its style is a bug in what wrote it.
  let mark = anyStyle(style)
  var cell: Line
  for s in line:
    let at = s.styles.find(mark)
    if at < 0:
      doAssert s.text.len == 0,
        "text outside the table's row: `" & s.text & "` beside <" & style & " ...>"
      continue
    if result.cells.len == 0 and cell.len == 0:
      result.outer = s.styles[0 ..< at]
    let inner = s.styles[at + 1 ..^ 1]
    if inner.len > 0 and inner[^1] == anyStyle(cellEnd):
      result.cells.add cell
      cell = @[]
    else:
      cell.add Span(text: s.text, styles: inner)
  result.cells.add cell
  for c in result.cells.mitems:
    # (the spaces round a `|` go; spaces in a style are what the cell shows: a shaded bar)
    if c.len > 0 and c[0].styles.len == 0:
      c[0].text = c[0].text.strip(trailing = false)
    if c.len > 0 and c[^1].styles.len == 0:
      c[^1].text = c[^1].text.strip(leading = false)
    c = c.filterIt(it.text.len > 0)

func cellsOf*(lines: seq[Line]): Grid =
  ## The table written in `lines`: its headings, if the first is a `th`, then a row for each `tr`.  Anything else, a
  ## second `th` or a row of another width, is a bug in what wrote it.
  doAssert lines.len > 0, "a table has a line"
  let same = anyStyle(sameStyle)
  for k, l in lines:
    if k == 0 and l.has(headingsStyle):
      result.headings = cellsIn(l, headingsStyle).cells
      continue
    doAssert l.has(rowStyle) and not l.has(headingsStyle),
      "a table's line after the first is a row: `" & l.text & "`"
    let (cells, outer) = cellsIn(l, rowStyle)
    result.rows.add row(cells, outer.filterIt(it != same), same = same in outer)
  if result.headings.len == 0 and result.rows.len > 0:
    result.headings = newSeq[Line](result.rows[0].cells.len)

func tableLine(cells: seq[Line], styles: seq[StyleName]): Line =
  ## The cells as a line of the markup, all in `styles` (the last `th` or `tr`), as it is written: `a | b`.
  for k, c in cells:
    if k > 0:
      result.add Span(text: " ", styles: styles)
      result.add Span(styles: styles & anyStyle(cellEnd))
      result.add Span(text: " ", styles: styles)
    for s in c:
      result.add Span(text: s.text, styles: styles & s.styles)
  if result.len == 0: # (one empty cell: a line in the style still)
    result.add Span(styles: styles)

func headingsLine*(headings: seq[Line]): Line =
  ## The headings of a table as a line of the markup (`<th a | b>`), each heading in its styles.
  tableLine(headings, @[anyStyle(headingsStyle)])

func headingsLine*(headings: seq[string]): Line =
  ## The same, for headings of plain text.
  headingsLine(headings.mapIt(plain(it)))

func rowLine*(cells: seq[Line], styles: seq[StyleName] = @[]): Line =
  ## A row of a table as a line of the markup (`<tr x | y>`), inside `styles` (`<select <tr ...>>`; `same`, in the
  ## group of the row above).
  tableLine(cells, styles & anyStyle(rowStyle))

func isNumber*(text: string): bool =
  ## Whether a cell is a number as the program writes one (`ui/units`): a sign (or `<`, `>`: a share, `<1%`, `ui/share`), digits with commas, a decimal part, and
  ## its unit if it has one (`+1,211.5m`, `7.4%`, `63.7km`), its commas between thousands; a duration (`4h41m`, `22m00s`, `1:02:03`); a count of a
  ## count (`2 of 31`, `2/107`); several of them, between spaces (`1m00s 2m00s`).
  let t = text.strip
  if t.len == 0:
    return false
  for sep in [" of ", "/"]:
    let parts = t.split(sep)
    if parts.len == 2 and parts.allIt(it.len > 0 and it.allCharsInSet(Digits)):
      return true
  if ' ' in t: # (several, the efforts in a range: `1m00s 2m00s`)
    return t.splitWhitespace.allIt(it.isNumber)
  if t.allCharsInSet(Digits + {':'}) and ':' in t:
    return t.split(':').allIt(it.len > 0)
  if t[0] in Digits and t[^1] in {'d', 'h', 'm', 's'} and
      t.allCharsInSet(Digits + {'d', 'h', 'm', 's'}):
    return true
  let unit = t.len - t.strip(leading = false, chars = Letters + {'%'}).len
  if unit > 3:
    return false
  let n = t[0 ..< t.len - unit] # (the number without its unit)
  var k = (if n.len > 0 and n[0] in {'+', '-', '<', '>'}: 1 else: 0)
  let start = k
  while k < n.len and (n[k] in Digits or n[k] == ','):
    inc k
  let whole = n[start ..< k].split(',')
    # (commas only between thousands: `81,89,93%` is a list, not a number)
  if whole[0].len notin 1 .. (if whole.len > 1: 3 else: int.high) or
      whole[1 ..^ 1].anyIt(it.len != 3):
    return false
  if k < n.len and n[k] == '.':
    inc k
    let decimals = k
    while k < n.len and n[k] in Digits:
      inc k
    if k == decimals:
      return false
  k == n.len

func numberColumns*(rows: seq[seq[Line]]): set[0 .. 31] =
  ## The columns whose cells are all numbers (an empty cell or a dash, nothing recorded, aside; one at least), to be
  ## aligned to the right.  (A column with nothing recorded in it says nothing of what it holds: text or numbers.)
  if rows.len == 0:
    return
  for c in 0 ..< min(32, rows[0].len):
    let given = rows.mapIt(it[c].text.strip).filterIt(it notin ["", "-"])
    if given.len > 0 and given.allIt(it.isNumber):
      result.incl c

type Ruled* = object
  ## A table laid out (`ruledRows`): its lines, each with the row it shows, and where its columns are, which what shows
  ## it uses (a window's cursor goes from cell to cell); with what it was laid out from, to lay it out again with
  ## other gaps (`fitted`).
  lines*: seq[RuledLine]
  columns*: seq[ColumnAt] ## of each column (the last: as wide as its widest line)
  grid*: Grid ## what it was laid out from
  room: Room
  indent, narrow: int
  alternate, lined: bool

func laidOut(
    c: Grid, room: Room, indent, narrow: int, alternate, lined: bool, gaps: seq[int]
): tuple[lines: seq[RuledLine], columns: seq[ColumnAt]] =
  ## The table read from its lines, laid out (`ruledRows`), with `gaps[k]` spaces after its column `k` (in a lined
  ## table, either side of its line, the first side one more if they do not divide).
  let header = c.headings
  let rows = c.rows.mapIt(it.cells)
  let rowStyles = c.rows.mapIt(it.styles)
  var groups = newSeq[int](rows.len)
    # (each row's group: one of its own, or the row above's if it is in the same)
  for k in 1 ..< rows.len:
    groups[k] = groups[k - 1] + (if c.rows[k].same: 0 else: 1)
  let right = numberColumns(rows)
  doAssert header.len > 0 and rows.allIt(it.len == header.len), "a cell for each column"
  for h in header:
    doAssert not unitInHeading(h.text),
      "the unit of " & h.text & " belongs in its cells"
  let headed = header.anyIt(it.width > 0) # (no headings: no line for them, and no rule)
  let all = (if headed: @[header] else: @[]) & rows
  let first = (if headed: -1 else: 0) # (the row the first of `all` is)
  func cellLines(cell: Line): seq[Line] =
    if narrow > 0:
      cell.wrapped(Room(columns: narrow, drawing: room.drawing))
    else:
      @[cell]

  var widths = newSeq[int](header.len)
  for r in all:
    for k in 0 ..< r.high:
      for l in cellLines(r[k]):
        widths[k] = max(widths[k], l.drawnWidth(room))
  doAssert gaps.len == header.high and (not lined or gaps.allIt(it >= 2)),
    "the spaces after each column but the last"
  func sides(k: int): tuple[before, after: int] =
    ## A lined table's spaces before and after the line after column `k`.
    ((gaps[k] + 1) div 2, gaps[k] div 2)

  func gap(k: int): Line =
    ## What follows column `k`, its spaces where a view adds room.
    if not lined:
      @[filling(" ".repeat(gaps[k]))]
    else:
      @[
        filling(" ".repeat(k.sides.before)),
        span("│", lineStyle),
        filling(" ".repeat(k.sides.after)),
      ]

  var column = indent
  for k in 0 ..< header.high:
    column += widths[k] + gap(k).width
  let lastWidth = max(minLastWidth, room.columns - column)
  var lastColumn = 0
    # (for a last column to the right: as wide as its widest cell, if that fits)
  for r in all:
    lastColumn = max(lastColumn, r[^1].drawnWidth(room))
  lastColumn = min(lastColumn, lastWidth)

  var lines: seq[tuple[row: int, lead, text: Line]]
  var used = 0 # how wide the last column is
  for n, r in all:
    var cells: seq[seq[Line]]
    for k in 0 ..< r.high:
      cells.add cellLines(r[k])
    cells.add r[^1].wrapped(Room(columns: lastWidth, drawing: room.drawing))
    let lastEmpty = r[^1].width == 0
      # (then nothing follows the last line between columns)
    for i in 0 ..< cells.mapIt(it.len).max:
      var lead: Line
      for k in 0 ..< r.high:
        let piece = (if i < cells[k].len: cells[k][i] else: @[])
        let pad = span(" ".repeat(max(0, widths[k] - piece.drawnWidth(room))))
        lead.add(
          if k in right:
            @[pad] & piece
          else:
            piece & @[pad]
        )
        if not (lastEmpty and k == r.high - 1):
          lead.add gap(k)
      var text = (if i < cells[^1].len: cells[^1][i] else: @[])
      if header.high in right and text.width > 0:
        text = @[span(" ".repeat(max(0, lastColumn - text.drawnWidth(room))))] & text
      lines.add (n + first, lead, text)
      used = max(used, text.drawnWidth(room))
  var inBand = newSeq[int](rows.len) # each row's group's place in its band
  for k in 1 ..< rows.len:
    if rowStyles.len > 0 and rowStyles[k] != rowStyles[k - 1]:
      inBand[k] = 0
    elif groups.len > 0 and groups[k] == groups[k - 1]:
      inBand[k] = inBand[k - 1]
    else:
      inBand[k] = inBand[k - 1] + 1
  let leads = rowStyles.mapIt(lead(it, room.drawing))
    # (the stand-ins a row's styles put before it: without colour, the `*` of a selected row)
  let reserved = (if room.drawing == dwPlain and not lined: plainLead else: 0)
  let most = max(reserved, leads.foldl(max(a, b), 0))
  for i, l in lines:
    let lead = (if l.row >= 0: leads[l.row] else: 0)
    let inRow = max(0, reserved - lead)
      # (the reserved columns after the row's stand-in, inside its styles: a selected row is `* ` then its first cell)
    var line = stripped(l.lead & l.text)
    if inRow > 0:
      line = @[span(" ".repeat(inRow))] & line
    if l.row >= 0 and rowStyles.len > 0 and rowStyles[l.row].len > 0:
      for s in line.mitems:
        s.styles = rowStyles[l.row] & s.styles
    if alternate and l.row >= 0 and inBand[l.row] mod 2 == 1:
      line = line.alternated
    if l.row == -1 and not lined:
      line = line.within(styleName"em")
    let inset = max(indent, most) - lead - inRow
      # (the stand-ins in the indent, if there is room: nothing moves)
    result.lines.add (
      l.row, (if inset > 0: @[span(" ".repeat(inset))] else: @[]) & line
    )
    if lined and l.row == -1 and header.len > 1 and
        (i == lines.high or lines[i + 1].row != -1):
      # the rule under the headings: crossed where a line divides the columns, as wide as the table
      var rule = plain(" ".repeat(max(indent, most)))
      for k in 0 ..< header.high:
        rule.add span("─".repeat(widths[k]), lineStyle)
        if not (used == 0 and k == header.high - 1):
          # (unless the last column is empty all through: no line before it)
          rule.add @[
            filling("─".repeat(k.sides.before), @[styleName(lineStyle)]),
            span("┼", lineStyle),
            filling("─".repeat(k.sides.after), @[styleName(lineStyle)]),
          ]
      rule.add span("─".repeat(used), lineStyle)
      result.lines.add (-1, rule)
  var at = max(indent, most)
    # (where the first column starts, as drawn: after the indent and the stand-ins)
  for k in 0 ..< header.high:
    result.columns.add (at, at + widths[k])
    at += widths[k] + gap(k).width
  result.columns.add (at, at + used)

func laidAgain(r: Ruled, gaps: seq[int]): Ruled =
  ## The table laid out as it was, with `gaps[k]` spaces after its column `k`.
  result = r
  (result.lines, result.columns) =
    laidOut(r.grid, r.room, r.indent, r.narrow, r.alternate, r.lined, gaps)

func ruledRows*(
    g: Grid, room: Room, indent = 0, narrow = 0, alternate = true, lined = false
): Ruled =
  ## The table, `indent` spaces in, as styled lines, each with the row it shows: every
  ## column but the last as wide as its widest cell (and its heading), or wrapped to `narrow` if that is not 0; the columns
  ## of numbers aligned to the right (`numberColumns`, the last too); the last wrapped to what is left of the room (but
  ## never narrower than `minLastWidth`), every cell measured as it is drawn there (`line.drawnWidth`: without colour
  ## literal text has its backticks), a newline in it starting a paragraph of its own.  Every row has as many cells as
  ## the headings (the headings are styled lines: a column about the selection in its style).  A row in styles
  ## (`Row.styles`: the selection) is in them all through, the lines between its columns too, outside the styles of its cells: a
  ## row of the selection is one band (without colour a `*` before it, its stand-in, and every other line a column further
  ## in, so that the columns line up; the `*` in the indent, if there is one).  A table without headings shows none (a list of labels and values: `nch packages
  ## NAME`).  With `alternate` (as every table is unless it says otherwise), every other row of a band is inside `alt`
  ## (`line.alternated`): rows told apart.  A band is a run of rows side by side in the same styles (the selected rows,
  ## the others), and each alternates from its own first row, so a selected row is always in the selection's colour
  ## (`alt+select` on every other one) and the selection still stands out.  Rows in one group (`Row.same`) are shaded as
  ## one, and it is every other group that is in `alt` (the near copies of a climb).  Not `lined`, the headings are in
  ## `em`, two spaces are between the columns, and there are no lines and no rule (a result listed: the module's
  ## documentation).  Each gap between columns, and the rule under the headings, has its spaces (its `─`) in `fill`
  ## (`line.fillStyle`): `printGap` of them, or as many as a window fits it with (`fitted`).
  Ruled(
    grid: g,
    room: room,
    indent: indent,
    narrow: narrow,
    alternate: alternate,
    lined: lined,
  ).laidAgain(newSeq[int](max(0, g.headings.high)).mapIt(printGap))

func ruledRows*(
    lines: seq[Line],
    room: Room,
    indent = 0,
    narrow = 0,
    alternate = true,
    lined = false,
): Ruled =
  ## The table written in `lines` (`cellsOf`), laid out (`ruledRows`).
  ruledRows(cellsOf(lines), room, indent, narrow, alternate, lined)

func fitted*(r: Ruled, room: Room): Ruled =
  ## The table (not lined) laid out again with its gaps fitted to `room` (a window's), as a spring: as near to the
  ## room's width as gaps of `minGap` (`plainMinGap` without colour) to `maxGap` spaces make it, the first gaps a space
  ## more when they do not divide; too wide, the window scrolls; too narrow, it grows no more.  Lined, as it is.
  let n = r.columns.high # (the gaps: one after each column but the last)
  if r.lined or n <= 0:
    return r
  let widest = r.lines.mapIt(it.line.drawnWidth(r.room)).foldl(max(a, b), 0)
  let fewest = (if room.drawing == dwPlain: plainMinGap else: minGap)
  let extra =
    clamp(room.columns - widest, n * (fewest - printGap), n * (maxGap - printGap))
  let (each, over) = (extra div n, extra mod n) # (`mod` takes the sign of `extra`)
  r.laidAgain(
    toSeq(0 ..< n).mapIt(printGap + each + (if it < abs(over): sgn(over)
      else: 0))
  )

func linesOf*(r: Ruled): seq[Line] =
  ## The lines of a table laid out (`ruledRows`), without the rows they show: as it is printed.
  r.lines.mapIt(it.line)

func ruled*(
    lines: seq[Line],
    room: Room,
    indent = 0,
    narrow = 0,
    alternate = true,
    lined = false,
): seq[Line] =
  ## The table written in `lines`, as `ruledRows()` makes it, without saying which row each line shows.
  ruledRows(lines, room, indent, narrow, alternate, lined).linesOf

func ruled*(
    g: Grid, room: Room, indent = 0, narrow = 0, alternate = true, lined = false
): seq[Line] =
  ## The table, as `ruledRows()` makes it, without saying which row each line shows.
  ruledRows(g, room, indent, narrow, alternate, lined).linesOf

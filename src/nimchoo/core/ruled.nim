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
## The lines are box-drawing characters, which the theme draws in its `lineStyle` wherever they are (`theme.nim`).  A cell
## is a styled line (`line.nim`: a command's name in `code`), wrapped by words like text.
## Pure: the room to lay out in is given (`line.Room`: how wide, and whether literal text is drawn with backticks there).

import std/[sequtils, strutils]
import ./line

{.push raises: [].}

const minLastWidth* = 30
  ## the last column is never narrower than this, however narrow the width

const units = ["kmh", "km", "m", "%", "bpm", "W", "s", "d", "h"]
  ## the units a number may carry: in its cell ("63.7km"), never in its heading ("distance/km")

func unitInHeading*(heading: string): bool =
  ## Whether a heading names a unit after a slash ("distance/km"): the unit belongs in the cells.
  let k = heading.rfind('/')
  k > 0 and heading[k + 1 ..^ 1] in units

type RuledLine* = tuple[row: int, line: Line]
  ## a line of a table and the row it shows (-1: the headings or the rule under them)

func ruledRows*(
    header: seq[Line],
    rows: seq[seq[Line]],
    room: Room,
    indent = 0,
    right: set[0 .. 31] = {},
    rowStyles: seq[seq[StyleName]] = @[],
    narrow = 0,
    alternate = true,
    groups: seq[int] = @[],
    lined = false,
): seq[RuledLine] =
  ## The table, `indent` spaces in, as styled lines, each with the row it shows: every column but the last as wide as its
  ## widest cell (and its heading), or wrapped to `narrow` if that is not 0; those in `right` aligned to the right (the last
  ## too); the last wrapped to what is left of the room (but never narrower than `minLastWidth`), every cell measured as it
  ## is drawn there (`line.drawnWidth`: without colour literal text has its backticks), a
  ## newline in it starting a paragraph of its own.  Every row has as many cells as the header (the headings are styled
  ## lines: a column about the selection in its style).  A row with styles in `rowStyles` (by row; none: plain) is in them
  ## all through, the lines between its columns too, outside the styles of its cells: a row of the selection is one band.
  ## Headings that are all empty are not shown (a list of labels and values: `nch packages NAME`).  With `alternate` (as every table
  ## is unless it says otherwise), every other row of a band is inside `alt` (`line.alternated`):
  ## rows told apart.  A band is a run of rows side by side with the same `rowStyles` (the selected rows, the others), and
  ## each alternates from its own first row, so a selected row is always in the selection's colour (`alt+select` on
  ## every other one) and the selection still stands out.  With `groups` (each row's group, by row), rows side by side in
  ## one group are shaded as one, and it is every other group that is in `alt` (the near copies of a climb).  Not `lined`,
  ## the headings are in `em`, two spaces are between the columns, and there are no lines and no rule (a result listed:
  ## the module's documentation).  Each gap between columns, and the rule under the headings, has its spaces
  ## (its `─`) in `fill` (`line.fillStyle`), where a view that fills its window adds more (`line.widened`).
  doAssert header.len > 0 and rows.allIt(it.len == header.len), "a cell for each column"
  doAssert rowStyles.len in [0, rows.len], "styles for every row, or none"
  doAssert groups.len in [0, rows.len], "a group for every row, or none"
  for h in header:
    doAssert not unitInHeading(h.text),
      "the unit of " & h.text & " belongs in its cells"
  let headed = header.anyIt(it.width > 0) # (no headings: no line for them, and no rule)
  let all = (if headed: @[header] else: @[]) & rows
  let first = (if headed: -1 else: 0) # (the row the first of `all` is)
  func cellLines(cell: Line): seq[Line] =
    if narrow > 0:
      cell.wrapped(Room(columns: narrow, marked: room.marked))
    else:
      @[cell]

  var widths = newSeq[int](header.len)
  for r in all:
    for k in 0 ..< r.high:
      for l in cellLines(r[k]):
        widths[k] = max(widths[k], l.drawnWidth(room))
  let gap =
    # what follows each column but the last, its spaces where a view adds room
    if not lined:
      @[filling("  ")]
    else:
      @[filling(" "), span("│"), filling(" ")]

  var column = indent
  for k in 0 ..< header.high:
    column += widths[k] + gap.width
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
    cells.add r[^1].wrapped(Room(columns: lastWidth, marked: room.marked))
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
          lead.add gap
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
  for i, l in lines:
    var line = stripped(l.lead & l.text)
    if l.row >= 0 and rowStyles.len > 0 and rowStyles[l.row].len > 0:
      for s in line.mitems:
        s.styles = rowStyles[l.row] & s.styles
    if alternate and l.row >= 0 and inBand[l.row] mod 2 == 1:
      line = line.alternated
    if l.row == -1 and not lined:
      line = line.within(styleName"em")
    result.add (l.row, (if indent > 0: @[span(" ".repeat(indent))] else: @[]) & line)
    if lined and l.row == -1 and header.len > 1 and
        (i == lines.high or lines[i + 1].row != -1):
      # the rule under the headings: crossed where a line divides the columns, as wide as the table
      var rule = plain(" ".repeat(indent))
      for k in 0 ..< header.high:
        rule.add span("─".repeat(widths[k]))
        if not (used == 0 and k == header.high - 1):
          # (unless the last column is empty all through: no line before it)
          rule.add @[filling("─"), span("┼"), filling("─")]
      rule.add span("─".repeat(used))
      result.add (-1, rule)

func ruledRows*(
    header: seq[string],
    rows: seq[seq[Line]],
    room: Room,
    indent = 0,
    right: set[0 .. 31] = {},
    rowStyles: seq[seq[StyleName]] = @[],
    narrow = 0,
    alternate = true,
    groups: seq[int] = @[],
    lined = false,
): seq[RuledLine] =
  ## The same, with headings of plain text.
  ruledRows(
    header.mapIt(plain(it)),
    rows,
    room,
    indent,
    right,
    rowStyles,
    narrow,
    alternate,
    groups = groups,
    lined = lined,
  )

func ruled*(
    header: seq[string],
    rows: seq[seq[Line]],
    room: Room,
    indent = 0,
    right: set[0 .. 31] = {},
    rowStyles: seq[seq[StyleName]] = @[],
    narrow = 0,
    alternate = true,
    lined = false,
): seq[Line] =
  ## The table as `ruledRows()` makes it, without saying which row each line shows.
  ruledRows(
    header, rows, room, indent, right, rowStyles, narrow, alternate, lined = lined
  )
    .mapIt(it.line)

func ruled*(
    header: seq[string],
    rows: seq[seq[string]],
    room: Room,
    indent = 0,
    right: set[0 .. 31] = {},
    narrow = 0,
    alternate = true,
    lined = false,
): seq[Line] =
  ## A table of plain cells.
  ruled(
    header,
    rows.mapIt(it.mapIt(plain(it))),
    room,
    indent,
    right,
    narrow = narrow,
    alternate = alternate,
    lined = lined,
  )

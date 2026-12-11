## A section's block: the lines a section gives, in the markup, read into pieces that the view lays out (`layout`):
## lines of text, blank lines, and tables (lines of `<th ...>` and `<tr ...>` side by side, `line.tableStyles`; a selected
## row is `<select <tr ...>>`).  The selection orders what is shown: the selected climbs come first.  Pure.

import std/[sequtils, strutils]
import ../../../core/line
import ../../library/ui/vocabulary

{.push raises: [].}

type
  PieceKind* = enum
    bkLine ## a line of text
    bkBlank ## a blank line
    bkTable
      ## a table: its headings (none: empty) and rows, each row in the styles round its `tr`

  Piece* = object ## what a section shows, in the order it was written
    case kind*: PieceKind
    of bkLine:
      line*: Line
    of bkBlank:
      discard
    of bkTable:
      headings*: seq[Line]
      rows*: seq[seq[Line]]
      rowStyles*: seq[seq[StyleName]]

func has(line: Line, style: string): bool =
  line.anyIt(anyStyle(style) in it.styles)

func cellsOf(
    line: Line, style: string
): tuple[cells: seq[Line], outer: seq[StyleName]] =
  ## The cells of a `th` or `tr` line, and the styles round it (`<select <tr ...>>`); in each cell the styles inside it.
  ## A table's line is all row: text outside its style is a bug in the section that wrote it.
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

func blockOf*(lines: seq[Line]): seq[Piece] =
  ## The pieces of a section's lines: `th` and `tr` lines side by side are one table (a `th` starts a new one; a `tr`
  ## with none above it, a table without headings).
  var inTable = false
  for l in lines:
    let kind =
      if l.has(headingsStyle):
        headingsStyle
      elif l.has(rowStyle):
        rowStyle
      else:
        ""
    let blank = l.allIt(it.text.strip.len == 0)
    if kind == "" or blank:
      inTable = false
      if blank:
        result.add Piece(kind: bkBlank)
      else:
        result.add Piece(kind: bkLine, line: l)
      continue
    let (cells, outer) = cellsOf(l, kind)
    if kind == headingsStyle or not inTable:
      result.add Piece(kind: bkTable)
      inTable = true
    if kind == headingsStyle:
      result[^1].headings = cells
    else:
      result[^1].rows.add cells
      result[^1].rowStyles.add outer

func headingsLine*(headings: seq[string]): Line =
  ## The headings of a table as a line of the markup (`<th a | b>`), from a list written once (`climbHeadings`).
  for k, h in headings:
    if k > 0:
      result.add Span(styles: @[anyStyle(headingsStyle), anyStyle(cellEnd)])
    result.add Span(text: h, styles: @[anyStyle(headingsStyle)])

func rowLine*(cells: seq[Line], selected = false): Line =
  ## A row of a table as a line of the markup (`<tr x | y>`, `<select <tr ...>>` if `selected`).
  let outer = (if selected: @[selectedStyle] else: @[])
  let row = anyStyle(rowStyle)
  for k, c in cells:
    if k > 0:
      result.add Span(styles: outer & @[row, anyStyle(cellEnd)])
    for s in c:
      result.add Span(text: s.text, styles: outer & @[row] & s.styles)

func isNumber*(text: string): bool =
  ## Whether a cell is a number as the program writes one (`ui/units`): a sign, digits with commas, a decimal part, and
  ## its unit if it has one (`+1,211.5m`, `7.4%`, `63.7km`); a duration (`4h41m`, `22m00s`, `1:02:03`); a count of a
  ## count (`2 of 31`, `2/107`).
  let t = text.strip
  if t.len == 0:
    return false
  for sep in [" of ", "/"]:
    let parts = t.split(sep)
    if parts.len == 2 and parts.allIt(it.len > 0 and it.allCharsInSet(Digits)):
      return true
  if t.allCharsInSet(Digits + {':'}) and ':' in t:
    return t.split(':').allIt(it.len > 0)
  if t[0] in Digits and t[^1] in {'d', 'h', 'm', 's'} and
      t.allCharsInSet(Digits + {'d', 'h', 'm', 's'}):
    return true
  let unit = t.len - t.strip(leading = false, chars = Letters + {'%'}).len
  if unit > 3:
    return false
  let n = t[0 ..< t.len - unit] # (the number without its unit)
  var k = (if n.len > 0 and n[0] in {'+', '-'}: 1 else: 0)
  let start = k
  while k < n.len and (n[k] in Digits or n[k] == ','):
    inc k
  if k == start or n[start] == ',':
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
  ## aligned to the right.
  if rows.len == 0:
    return
  for c in 0 ..< min(32, rows[0].len):
    var any = false
    var all = true
    for r in rows:
      let t = r[c].text.strip
      if t in ["", "-"]:
        continue
      if t.isNumber:
        any = true
      else:
        all = false
        break
    if any and all:
      result.incl c

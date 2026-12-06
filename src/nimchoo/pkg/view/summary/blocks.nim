## A section's block (dev/summary.md, F 22): the lines a section gives, in the markup, read into pieces that the view
## places by rank.  A line's rank is what its styles say: 1, a headline (`em` in it); 2, plain text; 3, the selected rows
## of a table (lines of `<th ...>` and `<tr ...>` side by side, `line.tableStyles`; a selected row is `<select <tr ...>>`);
## 4, an aside (`hide`, and no `em`); 5, the other rows of a table (all of them, if none is selected).  Lines of
## `<tc ...>` are the rows of a compact table (no headings, no lines: `ruled.ruledRows(compact)`), ranked the same.  A blank line ranks
## 6 (shown only when everything else is), unless it keeps a style: `<em >`, `<tr >` and `<hide >` are blank lines of
## ranks 1, 3 and 4.  The selection orders what is shown and never hides a row: the selected climbs come first, and the
## others when there is room (dev/summary.md, F 11 and 22).  Pure.

import std/[sequtils, strutils]
import ../../../core/[line, ruled]
import ../../library/ui/vocabulary

{.push raises: [].}

const
  selectedRank* = 3 ## the rank of a selected row of a table
  otherRank* = 5 ## the rank of a row of a table that is not selected
  spare* = 6
    ## the rank of a blank line with no style: shown only when everything else is
  ranks* = 1 .. spare

type
  PieceKind* = enum
    bkLine ## a line of text
    bkBlank ## a blank line
    bkTable
      ## a table: its headings (none: empty) and rows, each row in the styles round its `tr` (or `tc`)

  Piece* = object ## what a section shows, in the order it was written
    case kind*: PieceKind
    of bkLine, bkBlank:
      rank*: int ## 1 to `spare`
      line*: Line ## (empty for a blank)
    of bkTable:
      headings*: seq[Line]
      compact*: bool ## its rows are `tc`: no headings, no lines
      rows*: seq[seq[Line]]
      rowStyles*: seq[seq[StyleName]]

func has(line: Line, style: string): bool =
  line.anyIt(anyStyle(style) in it.styles)

func rankOf(line: Line): int =
  if line.has("em"):
    1
  elif line.has("hide"):
    4
  else:
    2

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
    if c.len > 0:
      c[0].text = c[0].text.strip(trailing = false)
    c = c.stripped.filterIt(it.text.len > 0)

func blockOf*(lines: seq[Line]): seq[Piece] =
  ## The pieces of a section's lines: `th` and `tr` lines side by side are one table (a `th` starts a new one; a `tr`
  ## with none above it, a table without headings); `tc` lines side by side are a compact table.
  var inTable = false
  for l in lines:
    let kind =
      if l.has(headingsStyle):
        headingsStyle
      elif l.has(rowStyle):
        rowStyle
      elif l.has(compactRowStyle):
        compactRowStyle
      else:
        ""
    let blank = l.allIt(it.text.strip.len == 0)
    if kind == "" or blank:
      inTable = false
      if blank:
        let rank =
          if l.has("em"):
            1
          elif tableStyles.anyIt(l.has(it)):
            selectedRank
          elif l.has("hide"):
            4
          else:
            spare
        result.add Piece(rank: rank, kind: bkBlank)
      else:
        result.add Piece(rank: rankOf(l), kind: bkLine, line: l)
      continue
    let (cells, outer) = cellsOf(l, kind)
    let compact = kind == compactRowStyle
    if kind == headingsStyle or not inTable or result[^1].compact != compact:
      result.add Piece(kind: bkTable, compact: compact)
      inTable = true
    if kind == headingsStyle:
      result[^1].headings = cells
    else:
      result[^1].rows.add cells
      result[^1].rowStyles.add outer

func unitRanks*(p: Piece): seq[int] =
  ## The rank of each part of a piece that is placed on its own: a line; each row of a table.
  case p.kind
  of bkLine, bkBlank:
    @[p.rank]
  of bkTable:
    p.rowStyles.mapIt(if selectedStyle in it: selectedRank else: otherRank)

func headingsLine*(headings: seq[string]): Line =
  ## The headings of a table as a line of the markup (`<th a | b>`), from a list written once (`climbHeadings`).
  for k, h in headings:
    if k > 0:
      result.add Span(styles: @[anyStyle(headingsStyle), anyStyle(cellEnd)])
    result.add Span(text: h, styles: @[anyStyle(headingsStyle)])

func rowLine*(cells: seq[Line], selected = false, compact = false): Line =
  ## A row of a table as a line of the markup (`<tr x | y>`, `<select <tr ...>>` if `selected`; `<tc ...>` if
  ## `compact`).
  let outer = (if selected: @[selectedStyle] else: @[])
  let row = anyStyle(if compact: compactRowStyle else: rowStyle)
  for k, c in cells:
    if k > 0:
      result.add Span(styles: outer & @[row, anyStyle(cellEnd)])
    for s in c:
      result.add Span(text: s.text, styles: outer & @[row] & s.styles)

func isNumber*(text: string): bool =
  ## Whether a cell is a number as the program writes one (`ui/units`): a sign, digits with commas, a decimal part
  ## (`+1,211.5`); a duration (`4h41m`, `22m00s`, `1:02:03`); a count of a count (`2 of 31`, `2/107`).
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
  var k = (if t[0] in {'+', '-'}: 1 else: 0)
  let start = k
  while k < t.len and (t[k] in Digits or t[k] == ','):
    inc k
  if k == start or t[start] == ',':
    return false
  if k < t.len and t[k] == '.':
    inc k
    let decimals = k
    while k < t.len and t[k] in Digits:
      inc k
    if k == decimals:
      return false
  k == t.len

func numberColumns*(rows: seq[seq[Line]], withUnits = false): set[0 .. 31] =
  ## The columns whose cells are all numbers (an empty cell or a dash, nothing recorded, aside; one at least), to be
  ## aligned to the right; `withUnits`, a number may be followed by its unit (`14.5km`: in a compact table, which has no
  ## headings to carry them, `ruled.unitInCell`).
  if rows.len == 0:
    return
  for c in 0 ..< min(32, rows[0].len):
    var any = false
    var all = true
    for r in rows:
      let t = r[c].text.strip
      if t in ["", "-"]:
        continue
      if t.isNumber or (withUnits and t.unitInCell):
        any = true
      else:
        all = false
        break
    if any and all:
      result.incl c

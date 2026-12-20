## What the tests ask of a span's styles.
import std/[sequtils, strutils]
import nimchoo/core/line

func styleOf*(s: Span): string =
  ## The innermost style of the span ("" for plain text), but `fill`, which says where room may be added, not how it looks.
  let looks = s.styles.filterIt($it != fillStyle)
  if looks.len == 0:
    ""
  else:
    $looks[^1]

func unfilled*(line: Line): Line =
  ## The line as it looks: without `fill` (where room may be added), the spans that are then alike joined.
  for s in line:
    let styles = s.styles.filterIt($it != fillStyle)
    if result.len > 0 and result[^1].styles == styles:
      result[^1].text.add s.text
    else:
      result.add Span(text: s.text, styles: styles)

func unshaded*(line: Line): Line =
  ## The line without `alt`, the shade of every other row of a table: what a test that is not about which rows are
  ## shaded looks at, whichever row it is.
  for s in line:
    result.add Span(text: s.text, styles: s.styles.filterIt($it != altStyle))

func texts*(lines: seq[Line]): seq[string] =
  ## Lines as they are shown without colour (a space not to be broken is a space).
  lines.mapIt(it.text.replace(noBreak, " "))

func cellsOf*(line: string): seq[string] =
  ## The cells of a line of a table (`core/tabular.nim`), without the spaces around them.
  line.split("│").mapIt(it.strip)

func unlinedCells*(line: string): seq[string] =
  ## The cells of a line of an unlined table (`tabular.ruledRows(lined = false)`: two spaces at least between columns), the
  ## empty ones left out.
  var cell = ""
  var spaces = 0
  for c in line & "  ":
    if c == ' ':
      inc spaces
      if spaces == 2 and cell.strip.len > 0:
        result.add cell.strip
        cell = ""
      elif spaces < 2:
        cell.add c
    else:
      if spaces >= 2:
        cell = ""
      spaces = 0
      cell.add c

func plainText*(lines: seq[Line]): string =
  ## Lines as they are shown without colour, one to a line.
  lines.texts.join("\n")

func emphasised*(s: Span): bool =
  ## Whether the span is in the style `em` (inside another, or alone).
  s.styles.anyIt($it == "em")

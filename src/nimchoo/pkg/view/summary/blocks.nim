## A section's block: the lines a section gives, in the markup, read into pieces that the view lays out (`layout`):
## lines of text, blank lines, and tables (lines of `<th ...>` and `<tr ...>` side by side, `tabular.cellsOf`; a selected
## row is `<select <tr ...>>`).  The selection orders what is shown: the selected climbs come first.  Pure.

import std/[sequtils, strutils]
import ../../../core/[line, tabular]

{.push raises: [].}

type
  PieceKind* = enum
    bkLine ## a line of text
    bkBlank ## a blank line
    bkTable ## a table: its lines, in the markup (`tabular.cellsOf`)

  Piece* = object ## what a section shows, in the order it was written
    case kind*: PieceKind
    of bkLine:
      line*: Line
    of bkBlank:
      discard
    of bkTable:
      lines*: seq[Line]

func blockOf*(lines: seq[Line]): seq[Piece] =
  ## The pieces of a section's lines: `th` and `tr` lines side by side are one table (a `th` starts a new one; a `tr`
  ## with none above it, a table without headings).
  var inTable = false
  for l in lines:
    let blank = l.allIt(it.text.strip.len == 0)
    if not l.isTableLine or blank:
      inTable = false
      if blank:
        result.add Piece(kind: bkBlank)
      else:
        result.add Piece(kind: bkLine, line: l)
      continue
    if l.anyIt(anyStyle(headingsStyle) in it.styles) or not inTable:
      result.add Piece(kind: bkTable)
      inTable = true
    result[^1].lines.add l

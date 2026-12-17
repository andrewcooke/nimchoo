## A section's block: what a section gives, in pieces that the view lays out (`layout`): lines of text, blank lines,
## and tables (lines of `<th ...>` and `<tr ...>` side by side, `tabular.cellsOf`; a selected row is `<select <tr
## ...>>`), a table with the things its rows show if it says (`window.Things`: a climb, that the window can open).  A
## section writes its lines in the markup and reads them into pieces (`blockOf`), then gives its tables their things
## (`withThings`) and the headings that sort them (`withSorts`: by a key of the things' subject, which the summary ranks
## them by, `ranked`; or by its own ranking, as an effort's time).  Pure.

import std/[options, sequtils, strutils]
import ../../../core/[line, tabular]
import ../../library/ui/window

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
      things*: Option[Things]
        ## what its rows show (one a row), if they are things the window can open
      sorts*: seq[ColumnSort] ## the headings that sort it

  ColumnSort* = object ## a heading that sorts a table, and the orders of its rows by it
    heading*: SortColumn
    better*, worse*: seq[int]
      ## its rows (from 0), the better first and the worse first; a row in neither (with no value) last either way.
      ## For a key, the summary fills them in (`ranked`)

func ranked*(c: ColumnSort): bool =
  ## Whether its orders are known (a section ranks its own columns; the summary those of a key).
  c.better.len > 0 or c.worse.len > 0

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

func withThings*(pieces: seq[Piece], things: seq[Option[Things]]): seq[Piece] =
  ## The pieces, their tables given what their rows show, in order (one for each table, none for a table of no things).
  result = pieces
  var k = 0
  for p in result.mitems:
    if p.kind == bkTable:
      doAssert k < things.len, "the things of each table"
      p.things = things[k]
      inc k
  doAssert k == things.len, "a table for each things"

func withSorts*(pieces: seq[Piece], sorts: seq[seq[ColumnSort]]): seq[Piece] =
  ## The pieces, their tables given the headings that sort them, in order (one for each table).
  result = pieces
  var k = 0
  for p in result.mitems:
    if p.kind == bkTable:
      doAssert k < sorts.len, "the sorts of each table"
      p.sorts = sorts[k]
      inc k
  doAssert k == sorts.len, "a table for each sorts"

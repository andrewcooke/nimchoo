## The summary's text for a thing: its title, then each section's block (`blocks`) laid out for the window (`ui/window`):
## its lines widened to the window where they say, its tables unlined, at their natural width (the window scrolls
## sideways), their numbers to the right.  The vertical space is placed from the shape of the text, so that every
## section is spaced alike: a blank line before each section, and before and after each table (but none between a
## headline, in `em`, and the table under it, which it is about); a blank line a section writes is kept (the ride's,
## before its tags); blank lines side by side are one, and none ends a section.  Folded in the window, a section shows
## its headline: its lines in `em`, the first its header (or its first line, if it has none in `em`).  A section with
## some of its rows selected and some not (`window.Section.partial`) can show its selected rows alone: its tables laid
## out with those only, a table with none left out (`window.foldOf`).  Without colour,
## its lines of text are `tabular.plainLead` columns in, as its tables' rows are, so that they line up (and a header has
## room for the window's cursor).  Printed, it is the same text in a room without a width (`boundless`: nothing
## widened).  Pure.

import std/[options, sequtils]
import ../../../core/[line, tabular]
import ../../library/ui/[vocabulary, window]
import ./blocks

{.push raises: [].}

type Shown* = object ## a section's block, for this thing
  name*: string
  pieces*: seq[Piece]

func tableRows(p: Piece, drawing: Drawing): seq[RuledLine] =
  ## The table, unlined, at its natural width.
  ruledRows(p.lines, Room(columns: unbounded, drawing: drawing))

func tableIn(p: Piece, room: Room): Laid =
  ## The table laid out for the window, its rows knowing their things.
  tableOf(tableRows(p, room.drawing), room, p.things)

func isRow(l: Line): bool =
  not l.anyIt(anyStyle(headingsStyle) in it.styles)

func isSelected(l: Line): bool =
  l.anyIt(selectedStyle in it.styles)

func partial(s: Shown): bool =
  ## Whether some of the section's rows are selected and some not.
  let rows = s.pieces.filterIt(it.kind == bkTable).mapIt(it.lines.filter(isRow)).concat
  rows.anyIt(it.isSelected) and not rows.allIt(it.isSelected)

func selectedOnly(p: Piece): seq[Piece] =
  ## The table with its selected rows only (and its headings, and the things of those rows); none if none is selected.
  let rows = p.lines.filterIt(it.isRow)
  let kept = toSeq(0 ..< rows.len).filterIt(rows[it].isSelected)
  if kept.len > 0:
    var things = p.things
    if things.isSome:
      things.get.ids = kept.mapIt(things.get.ids[it])
    result.add Piece(
      kind: bkTable,
      lines: p.lines.filterIt(not it.isRow) & kept.mapIt(rows[it]),
      things: things,
    )

func document*(title: Line, sections: seq[Shown], room: Room, folds: Folds): Laid =
  ## The text of a thing for a window `room` wide: its title, then its sections, spaced, each as `folds` says.
  let blankLine = textOf(@[newSeq[Span]()], room)
  let indent = rowIndent(room.drawing)
  result = textOf(@[], room).titled(title, room)
  for s in sections:
    var part = textOf(@[], room)
    var spaced = true # (a blank line before each section)
    var headline = false # (the last piece a headline, with no blank after it)
    var kept: seq[int] # (its lines in em, shown folded)
    let partial = s.partial
    let pieces =
      if folds.foldOf(s.name, partial) == fdSelected:
        s.pieces.mapIt(
          if it.kind == bkTable:
            it.selectedOnly
          else:
            @[it]
        ).concat
      else:
        s.pieces
    for p in pieces:
      case p.kind
      of bkBlank:
        spaced = true
        headline = false
      of bkLine:
        if spaced:
          part = part & blankLine
        headline = p.line.anyIt(styleName"em" in it.styles)
        if headline:
          kept.add part.lines.len
        part = part & textOf(@[indent & p.line], room)
        spaced = false
      of bkTable:
        if spaced or not headline:
          part = part & blankLine
        headline = false
        part = part & p.tableIn(room)
        spaced = true # (and after it)
    if part.lines.len > 0:
      if kept.len == 0:
        kept.add 1 # (the line after the blank before the section)
      result = result & part.section(s.name, kept, partial)

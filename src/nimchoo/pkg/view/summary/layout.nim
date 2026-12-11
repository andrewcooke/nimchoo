## The summary's text for a thing: its title, then each section's block (`blocks`) laid out for the window (`ui/window`):
## its lines widened to the window where they say, its tables unlined, at their natural width (the window scrolls
## sideways; in a wider window a space more between columns at most), their numbers to the right.  The vertical space is placed from the shape of the text, so that every
## section is spaced alike: a blank line before each section, and before and after each table (but none between a
## headline, in `em`, and the table under it, which it is about); a blank line a section writes is kept (the ride's,
## before its tags); blank lines side by side are one, and none ends a section.  Folded in the window, a section shows
## its headline: its lines in `em`, the first its header (or its first line, if it has none in `em`).  `full` is the
## same text printed (`--full`, a pipe), nothing widened.  Pure.

import std/[options, sequtils]
import ../../../core/[line, ruled]
import ../../library/ui/window
import ./blocks

{.push raises: [].}

type Shown* = object ## a section's block, for this thing
  name*: string
  pieces*: seq[Piece]

func tableLines(p: Piece, marked: bool): seq[Line] =
  ## The table, unlined, at its natural width.
  let headings =
    if p.headings.len > 0:
      p.headings
    else:
      newSeq[Line](p.rows[0].len)
  ruledRows(
    headings,
    p.rows,
    Room(columns: unbounded, marked: marked),
    right = numberColumns(p.rows),
    rowStyles = p.rowStyles,
    lined = false,
  )
    .mapIt(it.line)

func document*(title: Line, sections: seq[Shown], room: Room): Laid =
  ## The text of a thing for a window `room` wide: its title, then its sections, spaced.
  let blankLine = textOf(@[newSeq[Span]()], room)
  result = textOf(@[], room).titled(title, room)
  for s in sections:
    var part = textOf(@[], room)
    var spaced = true # (a blank line before each section)
    var headline = false # (the last piece a headline, with no blank after it)
    var kept: seq[int] # (its lines in em, shown folded)
    for p in s.pieces:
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
        part = part & textOf(@[p.line], room)
        spaced = false
      of bkTable:
        if spaced or not headline:
          part = part & blankLine
        headline = false
        part =
          part &
          tableOf(
            tableLines(p, room.marked),
            room,
            headed = p.headings.len > 0,
            spread = some(1),
          )
        spaced = true # (and after it)
    if part.lines.len > 0:
      if kept.len == 0:
        kept.add 1 # (the line after the blank before the section)
      result = result & part.section(s.name, kept)

func full*(title: Line, sections: seq[Shown], marked: bool): seq[Line] =
  ## The text of a thing as it is printed: its title, then its sections, spaced, nothing widened.
  let d = document(title, sections, Room(columns: 0, marked: marked))
  @[d.title.get] & d.lines

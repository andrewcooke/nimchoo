## What a page of the summary holds: the title, then what fits of the sections' blocks (`blocks`), each piece where its
## section wrote it.  The blocks and the size of the window are given.
##
## Fitting (dev/summary.md, F 22): the pieces are placed rank by rank, each rank round-robin across the sections in the
## user's order: a section's turn places its next part of the rank (a line, or a row of a table: the headings come with
## the first row placed), and a part that does not fit is passed over (the section keeps its turn; when a row of a table
## has no room, neither have the rows of its rank below it: they give way from the bottom).  A table is drawn with the
## rows placed, in the order they were written, its columns as wide as all its rows need (so that it keeps its shape as
## rows are added).  Blank lines with no style (and the one between two sections) are placed only when everything else
## is; blank lines side by side are one.  The sections with nothing shown end the page in a line of their names (in
## `bad`), room for which is kept while any is left out.  Every line but a table's is cut to the width (a table's last
## column is wrapped), and a table is widened to the window, the spaces spread evenly between its columns.  `full` is
## everything, for output that is read after (`--full`, a pipe), nothing widened.  Pure, but for `chosen`,
## which makes the forms it needs.
##
## A section gives its block in one or more forms, widest first (`sections.Form`): the first whose lines are all as
## wide as the window at most, drawn whole (`naturalWidth`), is shown, else the last (`chosen`).

import std/[sequtils, strutils]
import ../../core/[line, markup, ruled]
import ./[blocks, sections]

{.push raises: [].}

type
  Shown* = object ## a section's block for this page
    name*: string
    pieces*: seq[Piece]

  Placed = seq[seq[seq[bool]]]
    ## of each part (`blocks.unitRanks`) of each piece of each section, whether it is placed

func tableLines(p: Piece, placed: seq[bool], room: Room, fill: bool): seq[Line] =
  ## The table with the rows placed: drawn with them all, and the lines of the others left out; with `fill`, as wide as
  ## the room (`ruled.ruledRows(fill)`).
  let headings =
    if p.headings.len > 0:
      p.headings
    else:
      newSeq[Line](p.rows[0].len)
  for l in ruledRows(
    headings,
    p.rows,
    room,
    right = numberColumns(p.rows, withUnits = p.compact),
    rowStyles = p.rowStyles,
    compact = p.compact,
    fill = (if fill: room.columns else: 0),
  ):
    if l.row < 0 or placed[l.row]:
      result.add l.line

func naturalWidth*(pieces: seq[Piece], marked: bool): int =
  ## How wide the pieces are when nothing is cut or wrapped: the widest line, every row of a table placed.
  let unlimited = Room(columns: high(int) div 2, marked: marked)
  for p in pieces:
    case p.kind
    of bkLine:
      result = max(result, p.line.drawnWidth(unlimited))
    of bkBlank:
      discard
    of bkTable:
      for l in tableLines(p, p.rows.mapIt(true), unlimited, false):
        result = max(result, l.drawnWidth(unlimited))

proc chosen*(forms: seq[Form], room: Room): seq[Piece] =
  ## Of a section's forms (widest first; one at least), the first that fits the room's width drawn whole, else the last:
  ## each made only if those before it do not fit.
  doAssert forms.len > 0
  for f in forms:
    result = blockOf(f())
    if naturalWidth(result, room.marked) <= room.columns:
      return

func assembled(
    title: Line, sections: seq[Shown], placed: Placed, room: Room, cut: bool
): seq[Line] =
  ## The page as placed: blank lines side by side are one, and none ends it.  `cut` (a page in the window, not `full`):
  ## lines cut to the room, tables as wide as it.
  func put(lines: var seq[Line], l: Line) =
    if l.len == 0 and lines.len > 0 and lines[^1].len == 0:
      return
    lines.add(
      if cut:
        l.truncated(room.columns)
      else:
        l
    )

  result.put title
  for i, s in sections:
    for j, p in s.pieces:
      if not placed[i][j].anyIt(it):
        continue
      case p.kind
      of bkLine:
        result.put p.line
      of bkBlank:
        result.put newSeq[Span]()
      of bkTable:
        for l in tableLines(p, placed[i][j], room, cut):
          result.put l
  while result.len > 1 and result[^1].len == 0:
    result.setLen(result.len - 1)

func separated(sections: seq[Shown]): seq[Shown] =
  ## The sections, each after a blank line (one of rank `spare`), the first too: a section begins the same way wherever
  ## it is.
  for s in sections:
    result.add s
    result[^1].pieces = @[Piece(rank: spare, kind: bkBlank)] & s.pieces

func leftOut(sections: seq[Shown], placed: Placed): seq[string] =
  ## The sections with something to show and nothing shown.
  for i, s in sections:
    if s.pieces.anyIt(it.kind != bkBlank) and not placed[i].anyIt(it.anyIt(it)):
      result.add s.name

func leftLine(names: seq[string]): Line =
  let joined = names.join(", ")
  ~"<bad ... {joined}>"

func page*(title: Line, sections: seq[Shown], room: Room, height: int): seq[Line] =
  ## The page for a window `room.columns` wide and `height` lines high: the title, what fits of the sections, and the
  ## names of those left out.
  let ss = separated(sections)
  let ranked = ss.mapIt(it.pieces.mapIt(it.unitRanks))
  var placed: Placed = ranked.mapIt(it.mapIt(newSeq[bool](it.len)))
  var passed = placed
  func fits(placed: Placed): bool =
    let left = leftOut(ss, placed)
    assembled(title, ss, placed, room, true).len + (if left.len > 0: 1 else: 0) <= height

  for rank in ranks:
    if rank == spare and passed.anyIt(it.anyIt(it.anyIt(it))):
      break # (blank lines only when everything else is shown)
    var moved = true
    while moved:
      moved = false
      for i in 0 ..< ss.len:
        block turn:
          for j, units in ranked[i]:
            for k, r in units:
              if r != rank or placed[i][j][k] or passed[i][j][k]:
                continue
              var tried = placed
              tried[i][j][k] = true
              if fits(tried):
                placed = tried
                moved = true
                break turn
              for m in k ..< units.len: # (and the rows of its rank below it)
                if units[m] == rank:
                  passed[i][j][m] = true
  result = assembled(title, ss, placed, room, true)
  let left = leftOut(ss, placed)
  if left.len > 0:
    result.add leftLine(left).truncated(room.columns)

func full*(title: Line, sections: seq[Shown], room: Room): seq[Line] =
  ## Everything, under the title (a table's last column wrapped to the room; nothing else cut).
  let ss = separated(sections)
  assembled(title, ss, ss.mapIt(it.pieces.mapIt(it.unitRanks.mapIt(true))), room, false)

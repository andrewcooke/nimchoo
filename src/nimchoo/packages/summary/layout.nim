## What a page of the summary holds: the title, then what fits of the sections' blocks (`blocks`), each piece where its
## section wrote it.  Pure: the blocks and the size of the window are given.
##
## Fitting (dev/summary.md, F 22): the pieces are placed rank by rank, each rank round-robin across the sections in the
## user's order: a section's turn places its next piece of the rank (a line, or the next row of a table: its headings come
## with its first row), and a piece that does not fit is passed over (the section keeps its turn; a table that has no
## room for another row has its last).  Blank lines with no style (and the one between two sections) are placed only when
## everything else is; blank lines side by side are one.  The sections with nothing shown end the page in a line of
## their names (in `bad`), room for which is kept while any is left out.  Every line but a table's is cut to the width
## (a table's last column is wrapped).  `full` is everything, for output that is read after (`--full`, a pipe).

import std/[sequtils, strutils]
import ../../core/[line, markup, ruled]
import ./blocks

{.push raises: [].}

type
  Shown* = object ## a section's block for this page
    name*: string
    pieces*: seq[Piece]

  Placed = seq[seq[int]]
    ## of each piece of each section, how much is placed: 0 or 1 of a line, the rows of a table

func size(p: Piece): int =
  case p.kind
  of bkLine, bkBlank: 1
  of bkTable: p.rows.len

func tableLines(p: Piece, rows: int, room: Room): seq[Line] =
  let styles = p.rowStyles[0 ..< rows]
  let headings =
    if p.headings.len > 0:
      p.headings
    else:
      newSeq[Line](p.rows[0].len)
  ruledRows(
    headings,
    p.rows[0 ..< rows],
    room,
    right = numberColumns(p.rows),
    rowStyles = styles,
    alternate = styles.allIt(it.len == 0),
  )
    .mapIt(it.line)

func assembled(
    title: Line, sections: seq[Shown], placed: Placed, room: Room, cut: bool
): seq[Line] =
  ## The page as placed: blank lines side by side are one, and none ends it.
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
      let n = placed[i][j]
      if n == 0:
        continue
      case p.kind
      of bkLine:
        result.put p.line
      of bkBlank:
        result.put newSeq[Span]()
      of bkTable:
        for l in tableLines(p, n, room):
          result.put l
  while result.len > 1 and result[^1].len == 0:
    result.setLen(result.len - 1)

func separated(sections: seq[Shown]): seq[Shown] =
  ## The sections with a blank line between each two (one of rank `spare`).
  for i, s in sections:
    result.add s
    if i > 0:
      result[^1].pieces = @[Piece(rank: spare, kind: bkBlank)] & s.pieces

func leftOut(sections: seq[Shown], placed: Placed): seq[string] =
  ## The sections with something to show and nothing shown.
  for i, s in sections:
    if s.pieces.anyIt(it.kind != bkBlank) and placed[i].allIt(it == 0):
      result.add s.name

func leftLine(names: seq[string]): Line =
  let joined = names.join(", ")
  ~"<bad ... {joined}>"

func page*(title: Line, sections: seq[Shown], room: Room, height: int): seq[Line] =
  ## The page for a window `room.columns` wide and `height` lines high: the title, what fits of the sections, and the
  ## names of those left out.
  let ss = separated(sections)
  var placed: Placed = ss.mapIt(newSeq[int](it.pieces.len))
  var passed = ss.mapIt(newSeq[bool](it.pieces.len))
  func fits(placed: Placed): bool =
    let left = leftOut(ss, placed)
    assembled(title, ss, placed, room, true).len + (if left.len > 0: 1 else: 0) <= height

  for rank in ranks:
    if rank == spare and passed.anyIt(it.anyIt(it)):
      break # (blank lines only when everything else is shown)
    var moved = true
    while moved:
      moved = false
      for i, s in ss:
        for j, p in s.pieces:
          if p.rank != rank or passed[i][j] or placed[i][j] == p.size:
            continue
          var tried = placed
          inc tried[i][j]
          if fits(tried):
            placed = tried
            moved = true
            break # (the section's turn)
          passed[i][j] = true
  result = assembled(title, ss, placed, room, true)
  let left = leftOut(ss, placed)
  if left.len > 0:
    result.add leftLine(left).truncated(room.columns)

func full*(title: Line, sections: seq[Shown], room: Room): seq[Line] =
  ## Everything, under the title (a table's last column wrapped to the room; nothing else cut).
  let ss = separated(sections)
  assembled(title, ss, ss.mapIt(it.pieces.mapIt(it.size)), room, false)

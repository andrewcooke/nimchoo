## In tests, a section's block (`summary/blocks.Piece`) as it is printed: each line of text and of a drawing, each line of a table
## laid out (at its natural width, in colour).

import std/options
import nimchoo/core/[line, tabular]
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/view/summary/blocks

{.push raises: [].}

func linesIn*(pieces: seq[Piece]): seq[Line] =
  for p in pieces:
    case p.kind
    of bkHeadline:
      result.add p.lineOf
    of bkLine:
      result.add p.line
    of bkDrawing:
      result.add p.draw(unbounded).lines(none(Extent))
    of bkTable:
      result.add ruled(p.grid, room(unbounded))

func picturing*(lines: seq[Line]): Picture =
  ## A picture of the lines, whatever is chosen, an extent its columns.
  func drawn(chosen: Option[Extent]): seq[Line] =
    lines

  func columnsOf(e: Extent): Slice[int] =
    int(e.start) .. int(e.finish)

  Picture(lines: drawn, columns: columnsOf)

func drawing*(lines: seq[Line]): Piece =
  ## The picture as a piece, however many rows it may have.
  func draw(rows: int): Picture =
    picturing(lines)

  blocks.drawing(draw)

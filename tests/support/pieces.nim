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
      result.add p.draw(unbounded, none(Thing))(none(Extent), unbounded).lines
    of bkTable:
      result.add ruled(p.grid, room(unbounded))

func columnsOf*(e: Extent): Slice[int] =
  ## An extent that is its columns.
  int(e.start) .. int(e.finish)

func noFigure*(seen: Slice[int]): Line =
  ## The headline of a picture that says nothing of what is in sight.
  @[]

func picturing*(lines: seq[Line]): Picture =
  ## A picture of the lines, whatever is chosen, an extent its columns.
  result =
    func (chosen: Option[Extent], columns: int): Pictured =
      Pictured(lines: lines, chosen: chosen.map(columnsOf), headline: noFigure)

func drawing*(lines: seq[Line]): Piece =
  ## The picture as a piece, however many rows it may have.
  func draw(rows: int, source: Option[Thing]): Picture =
    picturing(lines)

  blocks.drawing(draw)

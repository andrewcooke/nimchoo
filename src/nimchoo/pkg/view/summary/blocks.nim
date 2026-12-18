## A section's block: what a section gives, in pieces that the view lays out (`layout`): lines of text, blank lines,
## and tables (`tabular.Grid`: a selected row in `select`), a table with the things its rows show if it says
## (`window.Things`: a climb, that the window can open; each row's id its thing's), and the headings that sort it
## (by a key of the things' subject, which the summary ranks them by, `ranked`; or by its own ranking, as a place).
## Pure.

import std/[options, sequtils]
import ../../../core/[line, tabular]
import ../../library/ui/laidout

{.push raises: [].}

type
  PieceKind* = enum
    bkLine ## a line of text
    bkBlank ## a blank line
    bkTable ## a table

  Piece* = object ## what a section shows, in the order it was written
    case kind*: PieceKind
    of bkLine:
      line*: Line
    of bkBlank:
      discard
    of bkTable:
      grid*: Grid
      things*: Option[Things]
        ## what its rows show, if they are things the window can open (each row's id its thing's)
      sorts*: seq[ColumnSort] ## the headings that sort it

  ColumnSort* = object ## a heading that sorts a table, and the orders of its rows by it
    heading*: SortColumn
    orders*: Option[Orders]
      ## none until they are known: a section ranks its own columns, the summary those of a key

  Orders* = object ## a table's rows (from 0) in an order, both ways
    better*, worse*: seq[int]
      ## the better first and the worse first; a row in neither (with no value) last either way

const blankPiece* = Piece(kind: bkBlank) ## a blank line

func piece*(line: Line): Piece =
  ## A line of text; blank if it has none, whatever its styles.
  if line.text.len == 0:
    blankPiece
  else:
    Piece(kind: bkLine, line: line)

func piece*(g: Grid, things = none(Things), sorts: seq[ColumnSort] = @[]): Piece =
  ## A table, the things its rows show (each row with its id), and the headings that sort it.
  doAssert things.isNone or g.rows.allIt(it.id.isSome), "a thing for each row"
  Piece(kind: bkTable, grid: g, things: things, sorts: sorts)

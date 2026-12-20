## A section's block: what a section gives, in pieces that the view lays out (`layout`): headlines (`NAME FIGURE:
## DETAILS`, what the section shows folded, the first its header), lines of text, blank lines, and tables
## (`tabular.Grid`: a selected row in `select`), a table with the things its rows show if it says
## (`laidout.Things`: a climb, that the window can open; each row's id its thing's), and the headings that sort it
## (by a key of the things' subject, which the summary ranks them by, `ranked`; or by its own ranking, as a place).
## Pure.

import std/[options, sequtils]
import ../../../core/[line, markup, tabular]
import ../../library/ui/laidout

{.push raises: [].}

type
  PieceKind* = enum
    bkHeadline ## a headline: a name, and what follows it
    bkLine ## a line of text
    bkBlank ## a blank line
    bkTable ## a table

  Piece* = object ## what a section shows, in the order it was written
    case kind*: PieceKind
    of bkHeadline:
      name*: string ## what it is about ("efforts"), its name in the window
      figure*: Line
        ## its figure, what the name is read with ("3", "343", "108.7km @ 4h51m,5h57m"); none: the name alone
      details*: Line ## what follows, after a colon ("1 gold"); none: nothing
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

func headline*(name: string, figure: Line, details: Line = @[]): Piece =
  ## A headline: what it is about, its figure, and what follows (every headline has this shape, so that it reads alike
  ## and its name and figure are one place for the cursor).
  Piece(kind: bkHeadline, name: name, figure: figure, details: details)

func titleOf*(p: Piece): Line =
  ## A headline's name and figure, as they are drawn, with the colon that ends them if details follow: the name in
  ## `em`, then a space and the figure ("efforts 3:").
  result = ~"<em {p.name}>"
  if p.figure.text.len > 0:
    result.add span(" ")
    result.add p.figure
  if p.details.text.len > 0:
    result.add span(":")

func lineOf*(p: Piece): Line =
  ## A headline, as it is drawn: its title (`titleOf`), then a space and the details, if there are any.
  p.titleOf & (if p.details.text.len > 0: @[span(" ")] & p.details
  else: @[])

func piece*(g: Grid, things = none(Things), sorts: seq[ColumnSort] = @[]): Piece =
  ## A table, the things its rows show (each row with its id), and the headings that sort it.
  doAssert things.isNone or g.rows.allIt(it.id.isSome), "a thing for each row"
  Piece(kind: bkTable, grid: g, things: things, sorts: sorts)

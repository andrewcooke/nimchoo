## A section's block: what a section gives, in pieces that the view lays out (`layout`): headlines (`NAME FIGURE:
## DETAILS`, what the section shows folded, the first its header), lines of text, drawings (which the cursor
## passes over), and tables
## (`tabular.Grid`: a selected row in `select`), a table with the things its rows show if it says
## (`laidout.Things`: a climb, that the window can open; each row's id its thing's), and the headings that sort it
## (by a key of the things' subject, which the summary ranks them by, `ranked`; or by its own ranking, as a place).
## Pure.

import std/[options, sequtils]
import ../../../core/[line, markup, tabular]
import ../../library/ui/laidout

{.push raises: [].}

type
  Item* = object
    ## a part of a headline's details: a place of the cursor, which may open something
    line*: Line
    jump*: Option[Jump] ## what Enter on it opens (`window.opening`); none: nothing

  PieceKind* = enum
    bkHeadline ## a headline: a name, and what follows it
    bkLine ## a line of text
    bkDrawing ## lines of a drawing
    bkTable ## a table

  Draw* = proc(columns, rows: int, source: Option[Thing]): Picture {.
    closure, noSideEffect, raises: []
  .}
    ## a picture (a profile) for a window of `columns`, in `rows` lines at most (either as many as it likes if `unbounded`): no place of the cursor, and
    ## moved sideways as one, as a table is; `source` the thing the summary was opened from; the window shows on it what the cursor's row is about (`extents`)

  Piece* = object ## what a section shows, in the order it was written
    case kind*: PieceKind
    of bkHeadline:
      name*: string ## what it is about ("efforts"), its name in the window
      figure*: Line
        ## its figure, what the name is read with ("3", "343", "108.7km @ 4h51m,5h57m"); none: the name alone
      details*: seq[Item]
        ## what follows, after a colon ("1 gold"), each item a place of the cursor; none: nothing
    of bkLine:
      line*: Line
    of bkDrawing:
      draw*: Draw
    of bkTable:
      grid*: Grid
      things*: Option[Things]
        ## what its rows show, if they are things the window can open (each row's id its thing's)
      sorts*: seq[ColumnSort] ## the headings that sort it
      extents*: seq[Option[Extent]]
        ## what each row is about on the picture of the thing (when an effort was ridden), in the table's own order,
        ## whichever rows the grid still has; empty: nothing

  ColumnSort* = object ## a heading that sorts a table, and the orders of its rows by it
    heading*: SortColumn
    orders*: Option[Orders]
      ## none until they are known: a section ranks its own columns, the summary those of a key

  Orders* = object ## a table's rows (from 0) in an order, both ways
    better*, worse*: seq[int]
      ## the better first and the worse first; a row in neither (with no value) last either way

func piece*(line: Line): Piece =
  ## A line of text (the layout spaces the pieces: a section writes no blank line).
  doAssert line.text.len > 0, "a line says something"
  Piece(kind: bkLine, line: line)

func drawing*(draw: Draw): Piece =
  ## A picture (a profile): lines that the cursor passes over, as it does a blank line, moved sideways as one.
  Piece(kind: bkDrawing, draw: draw)

func headline*(name: string, figure: Line, details: seq[Item]): Piece =
  ## A headline: what it is about, its figure, and what follows, item by item (every headline has this shape, so that
  ## it reads alike and its name and figure are one place for the cursor).
  doAssert details.allIt(it.line.text.len > 0), "an item says something"
  Piece(kind: bkHeadline, name: name, figure: figure, details: details)

func headline*(name: string, figure: Line, details: Line = @[]): Piece =
  ## A headline whose details are one item (none if they say nothing).
  headline(name, figure, (if details.text.len > 0: @[Item(line: details)]
    else: @[]))

func titleOf*(p: Piece): Line =
  ## A headline's name and figure, as they are drawn, with the colon that ends them if details follow: the name in
  ## `em`, then a space and the figure ("efforts 3:").
  result = ~"<em {p.name}>"
  if p.figure.text.len > 0:
    result.add span(" ")
    result.add p.figure
  if p.details.len > 0:
    result.add span(":")

func lineOf*(p: Piece): Line =
  ## A headline, as it is drawn: its title (`titleOf`), then its items, each after a space.
  result = p.titleOf
  for item in p.details:
    result.add span(" ")
    result.add item.line

func piece*(
    g: Grid,
    things = none(Things),
    sorts: seq[ColumnSort] = @[],
    extents: seq[Option[Extent]] = @[],
): Piece =
  ## A table, the things its rows show (each row with its id), the headings that sort it, and what its rows are about on
  ## the picture of the thing.
  doAssert things.isNone or g.rows.allIt(it.id.isSome), "a thing for each row"
  Piece(kind: bkTable, grid: g, things: things, sorts: sorts, extents: extents)

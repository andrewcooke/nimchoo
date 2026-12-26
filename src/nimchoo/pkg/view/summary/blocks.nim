## A section's block: what a section gives, in pieces that the view lays out (`layout`): headlines (`NAME: VALUES`, what
## the section shows folded, the first its header; how one is written is here alone: `headline`), lines of text,
## drawings (which the cursor passes over), and tables (`tabular.Grid`: a selected row in `select`), a table with the
## things its rows show if it says (`laidout.Things`: a climb, that the window can open; each row's id its thing's), and
## the headings that sort it (by a key of the things' subject, which the summary ranks them by, `ranked`; or by its own
## ranking, as a place).  Pure.

import std/[options, sequtils, strutils]
import ../../../core/[line, markup, tabular]
import ../../library/ui/laidout

{.push raises: [].}

type
  Item* = object
    ## a part of what follows a headline's name: a place of the cursor, which may open something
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
    ## a picture (a profile) for a window of `columns`, in `rows` lines at most (either as many as it likes if
    ## `unbounded`): no place of the cursor, and moved sideways as one, as a table is; `source` the thing the summary
    ## was opened from; the window shows on it what the cursor's row is about (`about`)

  Piece* = object ## what a section shows, in the order it was written
    case kind*: PieceKind
    of bkHeadline:
      name*: string ## what it is about ("efforts"), its name in the window
      items*: seq[Item] ## what follows, each item a place of the cursor; none: nothing
    of bkLine:
      line*: Line
    of bkDrawing:
      draw*: Draw
    of bkTable:
      grid*: Grid
      things*: Option[Things]
        ## what its rows show, if they are things the window can open (each row's id its thing's)
      sorts*: seq[ColumnSort] ## the headings that sort it
      about*: seq[Option[About]]
        ## what each row is about on the picture of the thing (when an effort was ridden), in the table's own order,
        ## whichever rows the grid still has; empty: nothing

  ColumnSort* = object ## a heading that sorts a table, and the orders of its rows by it
    heading*: SortColumn
    orders*: Option[Orders]
      ## none until they are known: a section ranks its own columns, the summary those of a key

  Orders* = object ## a table's rows (from 0) in an order, both ways
    better*, worse*: seq[int]
      ## the better first and the worse first; a row in neither (with no value) last either way

func sortsOf*(
    g: Grid, sortedBy: openArray[tuple[heading, key: string]]
): seq[ColumnSort] =
  ## The headings of the table that sort it, each by its key of the things' subject.
  for (heading, key) in sortedBy:
    let column = g.headings.mapIt(it.text).find(heading)
    doAssert column >= 0, "a heading that sorts is the table's"
    result.add ColumnSort(heading: SortColumn(column: column, key: some(key)))

func piece*(line: Line): Piece =
  ## A line of text (the layout spaces the pieces: a section writes no blank line).
  doAssert line.text.len > 0, "a line says something"
  Piece(kind: bkLine, line: line)

func drawing*(draw: Draw): Piece =
  ## A picture (a profile): lines that the cursor passes over, as it does a blank line, moved sideways as one.
  Piece(kind: bkDrawing, draw: draw)

func headline*(name: string, items: seq[Item]): Piece =
  ## A headline of items that are each a place of the cursor (tags, which open their pages): "tags: a b".
  doAssert items.allIt(it.line.text.len > 0), "an item says something"
  Piece(kind: bkHeadline, name: name, items: items)

func headline*(name: string, values: varargs[Line]): Piece =
  ## A headline, "zones: 122bpm·⌈154bpm (missing 45m34s)": every one is written so.  The name and its colon are a place
  ## of the cursor, which stays at the left when the window is scrolled sideways; what follows is another: the values
  ## that say something, a space between them.  Figures that are read as one are `line.dotted`, and what is only a
  ## remark on the value before it is a `note`.  Values are given apart, never joined with a comma first (a list in
  ## words is a `note`).
  var all: Line
  for v in values:
    doAssert ", " notin v.text or v.text.startsWith("("),
      "values are given apart: " & v.text
    if v.text.len > 0:
      if all.len > 0:
        all.add span(" ")
      all.add v
  headline(name, (if all.len > 0: @[Item(line: all)] else: @[]))

func note*(remark: Line): Line =
  ## A remark on the value before it in a headline: "(1 climb, 5 segments)", its brackets in `hide`.
  ~"<hide (>" & remark & ~"<hide )>"

func titleOf*(p: Piece): Line =
  ## A headline's name and its colon, as they are drawn: the name in `em`.
  ~"<em {p.name}>:"

func lineOf*(p: Piece): Line =
  ## A headline, as it is drawn: its title (`titleOf`), then its items, each after a space.
  result = p.titleOf
  for item in p.items:
    result.add span(" ")
    result.add item.line

func piece*(
    g: Grid,
    things = none(Things),
    sorts: seq[ColumnSort] = @[],
    about: seq[Option[About]] = @[],
): Piece =
  ## A table, the things its rows show (each row with its id), the headings that sort it, and what its rows are about on
  ## the picture of the thing.
  doAssert things.isNone or g.rows.allIt(it.id.isSome), "a thing for each row"
  Piece(kind: bkTable, grid: g, things: things, sorts: sorts, about: about)

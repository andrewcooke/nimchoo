## A picture of the thing in the window, or of the one that the cursor's row names, that a key shows in a box over the
## page, and hides again (`m` in the summary: a small map of the ride): on or off for every text the window shows until
## the key is pressed again (`pager`).  While it is on the box is there, empty with the cursor on a row that names
## nothing it can draw, so that what is seen says whether it is on.  The text's title stays in sight over it, and the
## keys move the text as without it; what the cursor's row is about is shown on the picture (`about.About`), the row
## named in the box's edge, as the row itself may be under the box.  Where the text lists things that the picture has
## behind (the rides round a climb), only those it shows are there: none with their section folded, the selected (`-`),
## or whatever there is (`=`).  Pure.

import std/[options, sequtils]
import ../../../core/[line, markup]
import ./[laidout, overlay]

{.push raises: [].}

const
  share = 0.8 ## of the window, each way, the most that the box takes
  widest = 4 ## the columns for each row, at most (twice as wide as high, as drawn)
  least = (columns: 24, rows: 6) ## a smaller picture is of no use

type
  Inset* = object
    name*: string ## "map": the box's heading, with no row to name
    key*: char ## none of the window's (`bindings.moveOf`)
    does*: string ## what it shows, for `?`: "a small map of it"
    page*: Option[Thing]
      ## the thing it is of, whatever the row; none: it is of what the cursor's row names
    subjects*: seq[string] ## those whose things it can draw
    context*: string
      ## the subject of what is behind the thing ("activities"): those of it the text lists, if it does (`Behind`)
    draw*: proc(t: Thing, behind: Behind, wider: float, columns, rows: int): Picture {.
      closure, raises: []
    .}
      ## the picture of the thing, `wider` than its own (1.0) by that factor, in so many columns and rows, or what to
      ## say in its place (`saying`)

  Pointed* = object ## what the cursor's row says to a picture
    thing*: Option[Thing] ## what the row shows, if its table says
    about*: Option[About]
    name*: Drawn ## the row, by the name of its thing, or its first cell

func insetSize*(room: Room): Option[tuple[columns, rows: int]] =
  ## The size of the picture in a window; none: the window is too small for one.
  let rows = int(share * float(room.textRows)) - borders
  let columns = min(int(share * float(room.columns)) - 4, widest * rows)
  if columns >= least.columns and rows >= least.rows:
    result = some((columns, rows))

func thingOf*(i: Inset, at: Pointed): Option[Thing] =
  ## The thing the picture is of, with the cursor there; none: the row names nothing it can draw.
  if i.page.isSome:
    i.page
  elif at.thing.isSome and at.thing.get.subject in i.subjects:
    at.thing
  else:
    none(Thing)

func saying*(line: Line): Picture =
  ## In place of a picture that cannot be drawn: why.
  result = proc(chosen: Option[About]): Pictured =
    Pictured(lines: @[line])

func insetOver*(
    page: seq[Drawn],
    title: Drawn,
    i: Inset,
    picture: Option[Picture],
    at: Pointed,
    room: Room,
): seq[Drawn] =
  ## The page with the inset's picture in a box over it, under the text's title, wherever the page is on the text; with
  ## no picture (the row names nothing it can draw) the box is as large, and empty.  Its heading is the cursor's row, if
  ## the picture is of that or shows what it is about; else the inset's name.  The page as it is, in a window too small.
  let size = room.insetSize
  if size.isNone:
    return page
  var heading = (~"<em {i.name}>").asDrawn(room.drawing)
  var lines: seq[Drawn]
  if picture.isSome:
    let drawn = picture.get()(at.about)
    lines = drawn.lines.mapIt(it.asDrawn(room.drawing))
    if i.page.isNone or drawn.marked:
      heading = at.name
  else:
    let empty = Drawn(newSeq[Span]()).padded(size.get.columns)
    lines = newSeqWith(size.get.rows, empty)
  var under = page
  under[0] = title.truncated(room.columns)
  under.boxed(heading, lines, room)

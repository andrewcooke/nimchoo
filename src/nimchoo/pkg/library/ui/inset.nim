## A picture of the thing in the window, or of the one that the cursor's row names, that a key shows in a box over the page, and hides again (`m` in the summary: a small
## map of the ride): on or off for every text the window shows until the key is pressed again (`pager`).  The text's
## title stays in sight over it, and the keys move the text as without it; what the cursor's row is about is shown on the
## picture (`about.About`), the row named in the box's edge, as the row itself may be under the box.  Pure.

import std/options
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
    key*: char ## none of the window's (`window.moveOf`)
    does*: string ## what it shows, for `?`: "a small map of it"
    shows*:
      proc(row: Option[Thing]): Option[Thing] {.closure, noSideEffect, raises: [].}
      ## the thing the picture is of, with the cursor on a row of the thing `row` (none: on no thing's): the page's own,
      ## whatever the row, or the row's; none: there is no picture then
    draw*: proc(t: Thing, columns, rows: int): Picture {.closure, raises: [].}
      ## the picture of the thing, in so many columns and rows, or what to say in its place (`saying`)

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

func saying*(line: Line): Picture =
  ## In place of a picture that cannot be drawn: why.
  result = proc(chosen: Option[About]): Pictured =
    Pictured(lines: @[line])

func insetOver*(
    page: seq[Drawn],
    title: Drawn,
    p: Picture,
    at: Pointed,
    name: Option[string],
    room: Room,
): seq[Drawn] =
  ## The page with the picture in a box over it, under the text's title, wherever the page is on the text.  Its heading
  ## is the picture's `name`, or the cursor's row if what that is about is shown on it, or if it is of the row (no `name`).
  let drawn = p(at.about)
  let heading =
    if name.isNone or drawn.chosen.isSome:
      at.name
    else:
      (~"<em {name.get}>").asDrawn(room.drawing)
  var under = page
  under[0] = title.truncated(room.columns)
  var lines: seq[Drawn]
  for l in drawn.lines:
    lines.add l.asDrawn(room.drawing)
  under.boxed(heading, lines, room)

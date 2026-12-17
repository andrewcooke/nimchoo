## In tests, what a text laid out for the window (`window.Laid`) knows of its lines, one fact at a time, a value a line:
## its lines (`linesOf`), the line of each one's headings (`heading`), its columns that stay (`frozen`) and the row of
## its table it shows (`row`); and a text already laid out as the window takes one (`fixed`, `showing`).

import std/[options, sequtils]
import nimchoo/core/line
import nimchoo/pkg/library/ui/window

{.push raises: [].}

func linesOf*(t: Laid): seq[Line] =
  t.lines.mapIt(it.line)

func heading*(t: Laid): seq[Option[int]] =
  t.lines.mapIt(
    if it.table.isSome:
      it.table.get.heading
    else:
      none(int)
  )

func frozen*(t: Laid): seq[int] =
  t.lines.mapIt(if it.table.isSome: it.table.get.frozen else: 0)

func row*(t: Laid): seq[Option[int]] =
  t.lines.mapIt(
    if it.table.isSome:
      some(it.table.get.row)
    else:
      none(int)
  )

func fixed*(t: Laid): LaidAs =
  ## The text as the window lays one out, whatever the room and the sections' states: as it is.
  result = proc(room: Room, folds: Choices): Laid =
    t

func showing*(t: Laid, room: Room): Showing =
  ## The text as the window shows it, opened in the room.
  opened(t.fixed, Choices(), room, 1000).showing

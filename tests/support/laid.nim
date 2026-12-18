## In tests, what a text laid out for the window (`laidout.Laid`) knows of its lines, as it is laid out (unfolded), one
## fact at a time, a value a line: its lines (`linesOf`), the line of each one's headings (`heading`), its columns that
## stay (`frozen`) and the row of its table it shows (`row`); the same of a text as shown (`laidout.Folded`); and a text
## already laid out as the window takes one (`fixed`, `showing`).

import std/[options, sequtils]
import nimchoo/core/line
import nimchoo/pkg/library/ui/[laidout, window]

{.push raises: [].}

func linesOf*(t: Folded): seq[Line] =
  t.lines.mapIt(it.line)

func heading*(t: Folded): seq[Option[int]] =
  toSeq(0 ..< t.lines.len).mapIt(t.heading(it))

func frozen*(t: Folded): seq[int] =
  toSeq(0 ..< t.lines.len).mapIt(t.frozen(it))

func row*(t: Folded): seq[Option[int]] =
  t.lines.mapIt(
    if it.table.isSome:
      some(it.row)
    else:
      none(int)
  )

func things*(t: Folded): seq[Option[Thing]] =
  ## Of each line, the thing it shows.
  toSeq(0 ..< t.lines.len).mapIt(t.thingOf(it))

func linesOf*(t: Laid): seq[Line] =
  t.unfolded.linesOf

func heading*(t: Laid): seq[Option[int]] =
  t.unfolded.heading

func frozen*(t: Laid): seq[int] =
  t.unfolded.frozen

func row*(t: Laid): seq[Option[int]] =
  t.unfolded.row

func fixed*(t: Laid): LaidAs =
  ## The text as the window lays one out, whatever the room and the sections' states: as it is.
  result = proc(room: Room, folds: Choices): Laid =
    t

func showing*(t: Laid, room: Room): Showing =
  ## The text as the window shows it, opened in the room.
  opened(t.fixed, Choices(), room, 1000).showing

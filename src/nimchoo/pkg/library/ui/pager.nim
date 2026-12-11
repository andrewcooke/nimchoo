## A command's result shown on the terminal: printed as it is when it fits the window, otherwise in the window
## (`window`), which the keys move until `q`, laid out again when the terminal is resized.  The work before the result
## (progress, warnings) is printed before the window opens, as usual.  When the window closes, its last page stays, the
## status line gives way to the text's last line, and the prompt comes after.  Output that is not a terminal, or input
## that is not (no keys to read), gets the text printed whole.  A command that pages through texts (the summary's
## things) opens the window, shows a text until a key asks for another (`n`, `p`) or to quit, reads that text, and so on
## (`openWindow`, `browse`, `closeWindow`).

import std/[options, sequtils, terminal]
import ../../../core/[globals, keys, line, markup, theme]
import ./[screen, window]

{.push raises: [].}

const windowNote* = ~"on a terminal, a list that does not fit is shown in a window that the keys move: up and down a line, left and right sideways (the first column and the headings stay), space and PgUp a page, Home and End to the ends; `?` shows the keys, `q` or Esc leaves the last page on the screen."
  ## what a listing's usage says of the window (a paragraph of its notes)

type
  TableAt* = proc(room: Room): seq[Line] {.closure, raises: [].}
    ## a table laid out for a room (its last column wrapped to it; at its natural width in the window: `unbounded`)

  Tabled* = object
    ## a result listed: what is said before its table, the table, what is said after it, and its last line ("done: 40 of
    ## 1,121 activities")
    before*: seq[Line]
    table*: TableAt
    after*: seq[Line]
    last*: Option[Line]

type Opened* = object ## the window, open on the terminal (the input raw)
  paint: Paint
  marked: bool
  saved: Saved
  resizing: Resizing
  height: int

proc openWindow*(g: Globals): Option[Opened] =
  ## The window opened, if stdout and stdin are terminals.
  if not g.terminal[osOut] or not isatty(stdin):
    return
  let saved = rawInput()
  if saved.isNone:
    return
  some(
    Opened(
      paint: g.paintOf(osOut),
      marked: g.room(osOut).marked,
      saved: saved.get,
      resizing: startScreen(),
      height: windowSize().height,
    )
  )

proc closeWindow*(g: Globals, w: Opened, last: Option[Line]) =
  ## The window closed: its last page stays, `last` in place of the status line, the prompt after.
  endScreen(w.resizing, w.height)
  restoreInput(w.saved)
  if last.isSome:
    g.show(osOut, last.get)

proc browse*(w: var Opened, laid: LaidOut, around: Around, folds: var Folds): Move =
  ## The text in the window from its top until a key asks to quit or (when paging, `around.place`) for another text:
  ## `mvQuit`, `mvNext` or `mvPrevious`.  Its sections folded as `folds` says, which the keys change (kept for the next
  ## text).
  var at = Position()
  var keys = false
  var width = -1
  var text: Laid
  while true:
    let size = windowSize()
    let room = Room(columns: size.width, marked: w.marked)
    if size.width != width:
      text = laid(room)
      width = size.width
    w.height = size.height
    let shown = text.folded(folds, w.marked)
    at = moved(at, mvStay, shown, room, w.height)
      # (after a resize the window may be past the end)
    drawPage(page(shown, at, around, room, w.height, keys), w.paint)
    let m = moveOf(nextKey())
    case m
    of mvQuit:
      return m
    of mvNext:
      if around.place.isSome and around.place.get.at + 1 < around.place.get.count:
        return m
    of mvPrevious:
      if around.place.isSome and around.place.get.at > 0:
        return m
    else:
      discard
    keys = m == mvKeys
    case m
    of mvFocusNext, mvFocusPrevious, mvFold, mvFoldAll, mvUnfoldAll:
      (at, folds) = refolded(at, folds, m, text, room, w.height)
    else:
      at = moved(at, m, shown, room, w.height)

proc showText*(g: Globals, printed: seq[Line], laid: LaidOut, last: Option[Line]) =
  ## A result and its last line on stdout: `printed` (laid out for `g.room(osOut)`) if it fits the window, or if stdout
  ## or stdin is not a terminal; otherwise in the window (`laid`: tables at their natural width), opening at its top.
  if g.terminal[osOut] and isatty(stdin) and
      not fits(printed, last, g.room(osOut), windowSize().height):
    var w = openWindow(g)
    if w.isSome:
      try:
        var folds = Folds() # (a result in no sections: nothing to fold)
        discard browse(w.get, laid, Around(last: last), folds)
      finally:
        closeWindow(g, w.get, last)
      return
  g.showAll(osOut, printed)
  if last.isSome:
    g.show(osOut, last.get)

proc laidOf*(l: Tabled, room: Room): Laid =
  ## A result listed as the window shows it: what is said before and after wrapped to the room, the table at its
  ## natural width, its headings and first column staying.
  textOf(l.before.mapIt(it.wrapped(room)).concat, room) &
    tableOf(l.table(Room(columns: unbounded, marked: room.marked)), room, headed = true) &
    textOf(l.after.mapIt(it.wrapped(room)).concat, room)

proc printed*(l: Tabled, room: Room): seq[Line] =
  ## A result listed as it is printed in `room` (its last line aside).
  l.before & l.table(room) & l.after

proc showTabled*(g: Globals, l: Tabled) =
  ## A result listed (`showText`, `laidOf`).
  showText(
    g,
    l.printed(g.room(osOut)),
    proc(room: Room): Laid =
      laidOf(l, room),
    l.last,
  )

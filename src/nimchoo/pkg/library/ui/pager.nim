## A command's result shown on the terminal: printed, or with `nch --window` (`-w`), when it does not fit the terminal,
## in the window (`window`), which the keys move until `q`, laid out again when the terminal is resized; `nch` alone
## opens the window unless `--no-window` says not (`wantsWindow`: the command's default, then what was typed).  The work
## before the result (progress, warnings) is printed before the window opens, as usual.  When the window closes, its
## last page stays, the status line gives way to the text's last line, and the prompt comes after.  Output that is not a
## terminal and input that is not (no keys to read) get the text printed whole, as does a window not asked for: as the
## window would show it were it as large as the text (`window.whole`).  A command that pages through texts (the
## summary's things) opens the window, shows a text until a key asks for another (`n`, `p`) or to quit, reads that text,
## and so on (`openWindow`, `browse`, `closeWindow`).

import std/[options, sequtils, terminal]
import ../../../core/[globals, keys, line, markup, tabular, theme]
import ./[browsing, laidout, pages, screen, window]

{.push raises: [].}

const windowNote* = ~"with `nch -w`, on a terminal, a list that does not fit is shown in a window that the arrows and the mouse's wheel move (`?` there shows the keys; `q` or Esc leaves the last page on the screen); without it, the list is printed whole."
  ## what a listing's usage says of the window (a paragraph of its notes)

type Tabled* = object
  ## a result listed: what is said before its table, the table (at its natural width: laid out in a `boundless`
  ## room, each line with the row it shows: `ruledRows`), what is said after it, and its last line ("done: 40 of 1,121
  ## activities")
  before*: seq[Line]
  table*: Ruled
  after*: seq[Line]
  last*: Option[Line]

type Opened* = object ## the window, open on the terminal (the input raw)
  paint: Paint
  saved: Saved
  resizing: Resizing
  height: int
  kept: Kept

func asksWindow*(choice: WindowChoice, byDefault: bool): bool =
  ## Whether the command line asks for the window: `--window`, or nothing said where the command opens it `byDefault`
  ## (`nch` alone), and not `--no-window`.
  case choice
  of wcDefault: byDefault
  of wcWindow: true
  of wcNoWindow: false

proc wantsWindow(g: Globals, byDefault: bool): bool =
  ## Whether the window may open: it is asked for (`asksWindow`), and stdout and stdin are terminals.
  g.window.asksWindow(byDefault) and g.terminal[osOut] and isatty(stdin)

proc openWindow*(g: Globals, byDefault: bool): Option[Opened] =
  ## The window opened, if it may be (`wantsWindow`).
  if not g.wantsWindow(byDefault):
    return
  let saved = rawInput()
  if saved.isNone:
    return
  some(
    Opened(
      paint: g.paintOf(osOut),
      saved: saved.get,
      resizing: startScreen(),
      height: windowSize().height,
    )
  )

proc closeWindow*(g: Globals, w: Opened, last: Option[Line]) =
  ## The window closed: its last page stays, `last` in place of the status line, the prompt after.
  endScreen(w.resizing, w.height)
  dropKeys()
  restoreInput(w.saved)
  if last.isSome:
    g.show(osOut, last.get)

proc browse*(
    w: var Opened,
    laid: LaidAs,
    around: Around,
    folds: var Choices,
    resume = none(View),
    on = none(Thing),
): Left =
  ## The text in the window, as `browsing` says, until a key asks to leave it: drawn, and a key waited for, again and
  ## again.  Its sections are as `folds` says, which the keys change (kept for the next text).
  var size = windowSize()
  func roomOf(w: Opened, size: tuple[width, height: int]): Room =
    room(size.width, w.paint.painting.drawing, rows = size.height)

  var room = w.roomOf(size)
  var b = begun(laid, folds, around, w.kept, room, resume, on)
  var picture = none(Shown) # (the picture shown, drawn for the room)
  var wheeled = false # (the last key was the mouse's wheel)
  while true:
    size = windowSize()
    w.height = size.height
    if w.roomOf(size) != room:
      room = w.roomOf(size)
      b = b.resized(room)
      picture = none(Shown)
    let wanted = b.pictured(room)
    let old =
      wanted.isSome and (picture.isNone or not picture.get.wanted.isSame(wanted.get))
    let slow = old and wanted.get.thing.isSome
    if not ((wheeled or slow) and keyWaiting()):
      # (a wheel turned fast sends notches faster than pages are drawn, as does a key held down where each row has a
      # picture to be drawn: only where it comes to is)
      if old:
        picture = some(wanted.get.drawnIn(room))
      drawPage(b.page(picture, room), w.paint, size.width)
    let key = nextKey()
    wheeled = key.kind in {kkWheelUp, kkWheelDown, kkWheelLeft, kkWheelRight}
    let next = b.pressed(key, room)
    b = next.state
    case next.kind
    of nxStay:
      discard
    of nxAct:
      b = b.saying(next.act())
    of nxLeave:
      w.kept = b.kept
      folds = b.view.showing.choices
      return next.left

proc showText*(g: Globals, printed: seq[Line], laid: LaidOut, last: Option[Line]) =
  ## A result and its last line on stdout: `printed`, unless the window is asked for (`--window`: `wantsWindow`) and
  ## it does not fit the terminal; then in the window (`laid`), opening at its top.
  if g.wantsWindow(byDefault = false) and
      not fits(printed, last, g.room(osOut), windowSize().height):
    var w = openWindow(g, byDefault = false)
    if w.isSome:
      try:
        var folds = Choices() # (a result in no sections: nothing to fold)
        let sectionless = proc(room: Room, folds: Choices): Laid =
          laid(room)
        discard browse(w.get, sectionless, Around(last: last), folds)
      finally:
        closeWindow(g, w.get, last)
      return
  g.showAll(osOut, printed)
  if last.isSome:
    g.show(osOut, last.get)

proc printedOf*(laid: LaidOut, room: Room, terminal: bool): seq[Line] =
  ## A result printed as the window would show it were it as high as the text: to a terminal, laid out for its width
  ## (`room`: a table's gaps as the window's, so that a result that fits does not look otherwise than one that does
  ## not); elsewhere as large as the text (`boundless`: a table as `ruled` lays it out, nothing wrapped).
  laid(if terminal: room else: room.boundless).whole

proc showText*(g: Globals, laid: LaidOut, last: Option[Line]) =
  ## A result and its last line on stdout (`showText`), printed as `printedOf` says.
  showText(g, printedOf(laid, g.room(osOut), g.terminal[osOut]), laid, last)

func laidOf*(l: Tabled, room: Room): Laid =
  ## A result listed as the window shows it: what is said before and after wrapped to the room, the table with its
  ## headings (if it has them) and first column staying.
  textOf(l.before.mapIt(it.wrapped(room)).concat, room) & tableOf(l.table, room) &
    textOf(l.after.mapIt(it.wrapped(room)).concat, room)

proc showTabled*(g: Globals, l: Tabled) =
  ## A result listed (`showText`, `laidOf`).
  showText(
    g,
    proc(room: Room): Laid =
      laidOf(l, room),
    l.last,
  )

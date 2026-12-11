## A command's result shown on the terminal: printed as it is when it fits the window, otherwise in the window
## (`window`), which the keys move until `q`, laid out again when the terminal is resized.  The work before the result
## (progress, warnings) is printed before the window opens, as usual.  When the window closes, its last page stays, the
## status line gives way to the text's last line, and the prompt comes after.  Output that is not a terminal, or input
## that is not (no keys to read), gets the text printed whole.

import std/[options, terminal]
import ../../../core/[globals, keys, line]
import ./[screen, window]

{.push raises: [].}

type Opening* = enum
  ## where the window opens on a text
  opTop ## at its start (a document read from the top)
  opEnd
    ## at its end (a list whose first row is printed last, next to the prompt: the window opens on what printing it
    ## would have shown)

proc browse(g: Globals, text: LaidOut, last: Option[Line], opening: Opening) =
  ## The window, until `q` (the input raw meanwhile).
  let paint = g.paintOf(osOut)
  let marked = g.room(osOut).marked
  let resizing = startScreen()
  var height = windowSize().height
  defer:
    endScreen(resizing, height)
      # (the status line's row: the last line, or the prompt, goes there)
    if last.isSome:
      g.show(osOut, last.get)
  var top =
    case opening
    of opTop:
      0
    of opEnd:
      high(int) div 2 # (held to the end below, once the text is laid out)
  var keys = false
  var width = -1
  var lines: seq[Line]
  while true:
    let size = windowSize()
    let room = Room(columns: size.width, marked: marked)
    if size.width != width:
      lines = text(room)
      width = size.width
    height = size.height
    let rows = rowsOf(height)
    top = moved(top, mvStay, lines.len, rows)
      # (after a resize the window may be past the end)
    drawPage(page(lines, top, last, room, height, keys), paint)
    let m = moveOf(nextKey())
    if m == mvQuit:
      return
    keys = m == mvKeys
    top = moved(top, m, lines.len, rows)

proc showText*(g: Globals, text: LaidOut, last: Option[Line], opening: Opening) =
  ## The text and its last line on stdout: in the window (opening where `opening` says) if both stdout and stdin are
  ## terminals and it does not fit the window, else printed (laid out for `g.room(osOut)`).
  let room = g.room(osOut)
  let lines = text(room)
  if g.terminal[osOut] and isatty(stdin) and
      not fits(lines, last, room, windowSize().height):
    let saved = rawInput()
    if saved.isSome:
      try:
        browse(g, text, last, opening)
      finally:
        restoreInput(saved.get)
      return
  g.showAll(osOut, lines)
  if last.isSome:
    g.show(osOut, last.get)

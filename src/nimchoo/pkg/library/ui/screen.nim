## A page drawn over the terminal (the summary, the window: `pager`): the screen taken once, then each page drawn from
## its top-left, line by line, each line cleared to its end and the rows below the page cleared, so that what was there
## before does not show through.  The screen is never erased whole: some terminals copy it into their scrollback when it
## is, so that every page would be kept there.  Drawn from a fixed place, not from where the cursor is, so that a
## resize, which makes some terminals wrap the lines above again, does not move it.  The cursor is hidden meanwhile, and
## the window's resizing is turned into a key (`SIGWINCH` interrupts the wait for a key: `core/keys`, `kkInterrupted`).
## The last page stays on the screen; the prompt comes below where the caller says.  As markup (`nch --no-style`), a
## line written is longer than the line laid out, and is cut at the window's edge: to see it all, widen the terminal.
##
## Escape sequences used: cursor home (ESC [ H), to a row (ESC [ n ; 1 H), erase to the end of the line (ESC [ K) and of
## the screen (ESC [ J), hide / show the cursor (ESC [ ? 25 l / h), report the mouse or not (ESC [ ?  1000 h / l, in the
## form with numbers, ESC [ ? 1006 h / l).  The mouse is reported for its wheel: terminals do not tell of that without
## the clicks, so that text is selected with Shift held meanwhile.

import std/[sequtils, strutils, terminal]
when defined(posix):
  import std/posix
import ../../../core/[columns, line, theme]

{.push raises: [].}

let SIGWINCH {.importc, header: "<signal.h>".}: cint # (not in std/posix)

const
  home = "\e[H"
  toLineEnd = "\e[K"
  toScreenEnd = "\e[J"
  hideCursor = "\e[?25l"
  showCursor = "\e[?25h"
  reportMouse = "\e[?1000h\e[?1006h"
  leaveMouse = "\e[?1006l\e[?1000l"

proc write(s: string) =
  try:
    stdout.write s
    stdout.flushFile
  except IOError:
    discard # (the terminal went away: nothing to tell it)

proc noop(sig: cint) {.noconv.} =
  discard
    # (the handler is there so that the signal interrupts the wait for a key; nothing to do here)

type Resizing* = object ## what was there for `SIGWINCH` before, to put back
  old: Sigaction

proc windowSize*(): tuple[width, height: int] =
  ## The window's size now (80 by 24 if it will not say).
  let (w, h) = (terminalWidth(), terminalHeight())
  ((if w > 0: w else: 80), (if h > 0: h else: 24))

proc startScreen*(): Resizing =
  ## Take the screen (as many new lines as it is high, so that what was on it goes up into the scrollback once, not
  ## under the pages), hide the cursor, ask for the mouse, and make a resize of the window interrupt the wait for a key
  ## (no `SA_RESTART`).
  var act: Sigaction
  act.sa_handler = noop
  discard sigemptyset(act.sa_mask)
  act.sa_flags = 0
  discard sigaction(SIGWINCH, act, result.old)
  write "\n".repeat(max(0, windowSize().height - 1)) & hideCursor & reportMouse

proc endScreen*(r: Resizing, below: int) =
  ## Leave the last page, the cursor shown at the start of the row `below` (from 1) with what is under it cleared, for
  ## the prompt or what is said after; the mouse and `SIGWINCH` as they were.
  var old = r.old
  discard sigaction(SIGWINCH, old, nil)
  write "\e[" & $below & ";1H" & toScreenEnd & leaveMouse & showCursor

func frameOf*(shown: seq[string], background = ""): string =
  ## What draws a page of lines (as they are drawn, in colour or not) over the screen: from the top-left, each line
  ## cleared to its end, the rows below cleared, in the theme's `background` (`theme.background`: none, the terminal's
  ## own); no new line after the last, so that a page as high as the window does not scroll it.
  let reset = (if background.len > 0: "\e[0m" else: "")
  home & shown.mapIt(it & background & toLineEnd & reset).join("\n") & background &
    toScreenEnd & reset

proc painted*(lines: seq[Drawn], paint: Paint, columns: int): seq[string] =
  ## The lines of a page as they are written on a screen `columns` wide (`theme.shown`): as markup, each cut at its
  ## edge (what is laid out fits it; its markup is longer).
  for l in lines:
    let text = paint.shown(l)
    result.add(
      if paint.painting == pnMarkup:
        text.firstColumns(columns)
      else:
        text
    )

proc drawPage*(lines: seq[Drawn], paint: Paint, columns: int) =
  ## The page, over the screen `columns` wide (in one write, so that it does not flicker).
  write frameOf(painted(lines, paint, columns), paint.background)

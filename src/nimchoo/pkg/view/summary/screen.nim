## The summary on the terminal: a page redrawn in place (from the top of the window: it is never taller than the window,
## so nothing scrolls), the cursor hidden meanwhile, and the window's resizing turned into a key (`SIGWINCH` interrupts
## the wait for a key: `core/keys`, `kkInterrupted`).  The last page stays on the screen, the prompt below it.
##
## Escape sequences used: cursor home (ESC [ H), erase the screen (ESC [ 2 J), hide / show the cursor (ESC [ ? 25 l / h).

import std/[strutils, terminal]
when defined(posix):
  import std/posix
import ../../../core/[line, theme]

{.push raises: [].}

let SIGWINCH {.importc, header: "<signal.h>".}: cint # (not in std/posix)

const
  home = "\e[H\e[2J"
  hideCursor = "\e[?25l"
  showCursor = "\e[?25h"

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

proc startScreen*(): Resizing =
  ## Hide the cursor, and make a resize of the window interrupt the wait for a key (no `SA_RESTART`).
  var act: Sigaction
  act.sa_handler = noop
  discard sigemptyset(act.sa_mask)
  act.sa_flags = 0
  discard sigaction(SIGWINCH, act, result.old)
  write hideCursor

proc endScreen*(r: Resizing) =
  ## Leave the last page, the prompt below it, the cursor shown; `SIGWINCH` as it was.
  var old = r.old
  discard sigaction(SIGWINCH, old, nil)
  write "\n" & showCursor

proc windowSize*(): tuple[width, height: int] =
  ## The window's size now (80 by 24 if it will not say).
  let (w, h) = (terminalWidth(), terminalHeight())
  ((if w > 0: w else: 80), (if h > 0: h else: 24))

proc drawPage*(lines: seq[Line], paint: Paint) =
  ## The page, from the top of the window (in one write, so that it does not flicker).
  var shown: seq[string]
  for l in lines:
    shown.add paint.shown(l)
  write home & shown.join("\n")

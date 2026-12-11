## The window: a text taller than the terminal shown a window's height at a time, the keys moving it (`pager`), with a
## status line at the bottom: which lines are shown, of how many, whether there is more above (`↑`) or below (`↓`), and
## the text's last line (`done: 40 of 1,121 activities`); `?` shows the keys in its place.  Pure: what a key does, where
## the window may be, and what a page holds; the drawing is `screen`'s.

import std/[options, sequtils]
import ../../../core/[keys, line, markup]
import ./units

{.push raises: [].}

type
  LaidOut* = proc(room: Room): seq[Line] {.closure, raises: [].}
    ## a text laid out for a room (a table wrapped to its width), again when the window is resized

  Move* = enum
    mvStay ## nothing moves (an unknown key; a resized window: the page is drawn again)
    mvLineUp
    mvLineDown
    mvPageUp
    mvPageDown
    mvTop
    mvEnd
    mvKeys ## the keys in place of the status line, until the next key
    mvQuit

const keysLine* = ~"<hide ↑ ↓ (k j): a line · space PgDn, PgUp b: a page · Home End (g G): the top, the end · q: quit>"
  ## what `?` shows in place of the status line

func moveOf*(k: Key): Move =
  ## What a key does.
  case k.kind
  of kkUp:
    mvLineUp
  of kkDown:
    mvLineDown
  of kkPageUp:
    mvPageUp
  of kkPageDown:
    mvPageDown
  of kkHome:
    mvTop
  of kkEnd:
    mvEnd
  of kkChar:
    case k.c
    of 'k': mvLineUp
    of 'j': mvLineDown
    of ' ': mvPageDown
    of 'b': mvPageUp
    of 'g': mvTop
    of 'G': mvEnd
    of '?': mvKeys
    of 'q', 'Q', '\x03': mvQuit
    else: mvStay
  of kkEnded:
    mvQuit
  of kkLeft, kkRight, kkBackTab, kkOther, kkInterrupted:
    mvStay

func rowsOf*(height: int): int =
  ## How many lines of the text a window `height` rows high shows (the last row is the status line).
  max(1, height - 1)

func moved*(top: int, m: Move, total, rows: int): int =
  ## Where the window's first line is after the move, for a text of `total` lines shown `rows` at a time: never before
  ## the first line, nor so far that the window shows less than it could.
  let last = max(0, total - rows)
  let wanted =
    case m
    of mvLineUp:
      top - 1
    of mvLineDown:
      top + 1
    of mvPageUp:
      top - rows
    of mvPageDown:
      top + rows
    of mvTop:
      0
    of mvEnd:
      last
    of mvStay, mvKeys, mvQuit:
      top
  max(0, min(wanted, last))

func fits*(lines: seq[Line], last: Option[Line], room: Room, height: int): bool =
  ## Whether the text, its last line and the prompt after them fit a window `height` rows high and `room` wide, so that
  ## it is printed as it is, with no window.
  var n = lines.len + 1 # (the prompt)
  if last.isSome:
    inc n
  n <= height and lines.allIt(it.drawnWidth(room) <= room.columns)

func statusLine*(top, rows, total: int, last: Option[Line], room: Room): Line =
  ## The status line: the lines shown and how many there are, an arrow where there is more, the text's last line, and
  ## at the right how to see the keys; as wide as the room.
  let first = count(top + 1)
  let final = count(min(top + rows, total))
  let all = count(total)
  let up = (if top > 0: " ↑" else: "")
  let down = (if top + rows < total: " ↓" else: "")
  var l = ~"<hide {first}–{final} of {all}{up}{down}>"
  if last.isSome:
    l.add ~" · " & last.get
  l.add ~"<fill><hide ? keys>"
  widened(@[l], room.columns - l.drawnWidth(room))[0].truncated(room.columns)

func page*(
    lines: seq[Line], top: int, last: Option[Line], room: Room, height: int, keys: bool
): seq[Line] =
  ## The page of a window `height` rows high and `room` wide, its first line the text's `top`: the lines (each cut to
  ## the width), blank rows after the end of the text, and the status line (or, with `keys`, the keys).
  let rows = rowsOf(height)
  for k in top ..< top + rows:
    result.add(
      if k < lines.len:
        lines[k].truncated(room.columns)
      else:
        newSeq[Span]()
    )
  result.add(
    if keys:
      keysLine.truncated(room.columns)
    else:
      statusLine(top, rows, lines.len, last, room)
  )

## The window: a text larger than the terminal shown a window at a time, the keys moving it up and down and sideways
## (`pager`), with a status line at the bottom: which rows are shown, of how many, arrows where there is more, and the
## text's last line (`done: 40 of 1,121 activities`); `?` shows the keys in its place.  What stays put: a table's
## headings take the first row when they have gone off the top and its rows are still shown, and a table's first column
## stays at the left when the window is scrolled sideways (the start of an activity: which row it is).  A line cut at
## an edge is marked there (`‹`, `›`).  A table is laid out at its natural width (nothing wrapped: the window scrolls
## instead), and widened to the window where it is narrower (`line.widened`: its gaps).  Pure: what a key does, where
## the window may be, and what a page holds; the drawing is `screen`'s.

import std/[options, sequtils]
import ../../../core/[keys, line, markup]
import ./units

{.push raises: [].}

const unbounded* = 1_000_000
  ## the columns of a room that wraps nothing: a table laid out at its natural width

type
  Laid* = object
    ## a text laid out for the window, with what the window needs to know of each line
    lines*: seq[Line]
    heading*: seq[int]
      ## of each line, the line of its table's headings (that line itself for the headings; -1: not in a table with
      ## headings)
    frozen*: seq[int]
      ## of each line, the columns at its left that stay when the window is scrolled sideways (a table's first column
      ## and the gap after it; 0: the line moves whole)

  LaidOut* = proc(room: Room): Laid {.closure, raises: [].}
    ## a text laid out for a room (as wide as the window), again when the window is resized

  Position* = object ## where the window is on the text
    top*: int ## the first line shown (under the headings that stay, if any)
    left*: int ## the first column shown (right of the column that stays)

  Move* = enum
    mvStay ## nothing moves (an unknown key; a resized window: the page is drawn again)
    mvLineUp
    mvLineDown
    mvPageUp
    mvPageDown
    mvTop
    mvEnd
    mvLeft
    mvRight
    mvKeys ## the keys in place of the status line, until the next key
    mvQuit

const
  sideways* = 8
    ## the columns a key moves the window sideways (one at a time is too slow to be of use)
  keysLine* = ~"<hide ↑ ↓ (k j): a line · ← → (h l): sideways · space PgDn, PgUp b: a page · Home End (g G): the ends · q: quit>"
    ## what `?` shows in place of the status line

func textOf*(lines: seq[Line]): Laid =
  ## Lines of text: in no table, moving whole.
  Laid(lines: lines, heading: lines.mapIt(-1), frozen: lines.mapIt(0))

func firstGap(line: Line): int =
  ## The columns up to the end of the line's first gap between columns (`fillStyle`); 0 if it has none.
  var at = 0
  for s in line:
    at += @[s].width
    if anyStyle(fillStyle) in s.styles:
      return at

func tableOf*(lines: seq[Line], room: Room, headed: bool): Laid =
  ## The lines of a table (`ruled`, laid out at its natural width: `unbounded`), its first line its headings if `headed`:
  ## widened to the room if narrower, its first column staying.
  let widest = lines.mapIt(it.drawnWidth(room)).foldl(max(a, b), 0)
  let shown =
    if widest < room.columns:
      widened(lines, room.columns - widest)
    else:
      lines
  let keep = (if shown.len > 0: firstGap(shown[0]) else: 0)
  Laid(
    lines: shown, heading: shown.mapIt(if headed: 0 else: -1), frozen: shown.mapIt(keep)
  )

func `&`*(a, b: Laid): Laid =
  ## One text after the other.
  result = a
  result.lines.add b.lines
  result.frozen.add b.frozen
  for h in b.heading:
    result.heading.add(
      if h < 0:
        h
      else:
        h + a.lines.len
    )

func moveOf*(k: Key): Move =
  ## What a key does.
  case k.kind
  of kkUp:
    mvLineUp
  of kkDown:
    mvLineDown
  of kkLeft:
    mvLeft
  of kkRight:
    mvRight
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
    of 'h': mvLeft
    of 'l': mvRight
    of ' ': mvPageDown
    of 'b': mvPageUp
    of 'g': mvTop
    of 'G': mvEnd
    of '?': mvKeys
    of 'q', 'Q', '\x03': mvQuit
    else: mvStay
  of kkEnded:
    mvQuit
  of kkBackTab, kkOther, kkInterrupted:
    mvStay

func rowsOf*(height: int): int =
  ## How many lines of the text a window `height` rows high shows (the last row is the status line).
  max(1, height - 1)

func held(t: Laid, top: int): bool =
  ## Whether, with the window's first line at `top`, a table's headings stay above it (gone off the top, the table
  ## still shown).
  top < t.lines.len and t.heading[top] >= 0 and t.heading[top] < top

func lastTop(t: Laid, rows: int): int =
  ## The furthest the window's first line goes: the last line shown at the bottom (one line more when headings stay).
  result = max(0, t.lines.len - rows)
  if result > 0 and t.held(result):
    result = min(result + 1, t.lines.high)

func widest(t: Laid, room: Room): int =
  t.lines.mapIt(it.drawnWidth(room)).foldl(max(a, b), 0)

func moved*(p: Position, m: Move, t: Laid, room: Room, height: int): Position =
  ## Where the window is after the move, for a window `room` wide and `height` high: never before the start of the text,
  ## nor so far down or right that the window shows less than it could.
  let rows = rowsOf(height)
  let page = max(1, rows - 1) # (a line of the last page stays in sight)
  var top = p.top
  var left = p.left
  case m
  of mvLineUp:
    top -= 1
  of mvLineDown:
    top += 1
  of mvPageUp:
    top -= page
  of mvPageDown:
    top += page
  of mvTop:
    top = 0
  of mvEnd:
    top = t.lines.len
  of mvLeft:
    left -= sideways
  of mvRight:
    left += sideways
  of mvStay, mvKeys, mvQuit:
    discard
  Position(
    top: max(0, min(top, lastTop(t, rows))),
    left: max(0, min(left, t.widest(room) - room.columns)),
  )

func fits*(lines: seq[Line], last: Option[Line], room: Room, height: int): bool =
  ## Whether the text as printed, its last line and the prompt after them fit a window `height` rows high and `room`
  ## wide, so that it is printed as it is, with no window.
  var n = lines.len + 1 # (the prompt)
  if last.isSome:
    inc n
  n <= height and lines.allIt(it.drawnWidth(room) <= room.columns)

func shownLines(t: Laid, top, rows: int): seq[int] =
  ## The lines a page shows, by their place in the text: the headings that stay, then from `top`.
  if t.held(top):
    result.add t.heading[top]
  var k = top
  while result.len < rows and k < t.lines.len:
    result.add k
    inc k

func mark(text: string, covered, line: Line): Span =
  ## A mark that the line goes on past an edge, in place of the column `covered`: in that column's styles (the line's
  ## last, if the line has ended before it), so that it stays in the row's band (the selection, `alt`), and dim.
  let under =
    if covered.len > 0:
      covered[0].styles
    elif line.len > 0:
      line[^1].styles
    else:
      @[]
  Span(text: text, styles: under.filterIt(string(it) != fillStyle) & @[styleName"hide"])

func cut(t: Laid, k, left: int, room: Room): Line =
  ## The line `k` as the window shows it, `left` columns along: its columns that stay, then those in sight; marked where
  ## it goes on past an edge.
  let l = t.lines[k].asDrawn(room.marked)
  let n = l.width
  let keep = (if t.frozen[k] < room.columns: t.frozen[k]
  else: 0)
  let start = keep + left # (the first column in sight after those that stay)
  let space = room.columns - keep
  var moving = l.sliced(start, start + space)
  if n > start + space: # (it goes on to the right)
    let edge = moving.sliced(space - 1, space)
    moving = moving.sliced(0, space - 1) & @[mark("›", edge, l)]
  if left > 0 and n > keep: # (and to the left)
    moving = @[mark("‹", moving.sliced(0, 1), l)] & moving.sliced(1, space)
  l.sliced(0, keep) & moving

func counted(t: Laid, k: int): int =
  ## How many of the text's lines up to `k` are not headings (the rows of a table, the lines of text).
  for j in 0 .. min(k, t.lines.high):
    if t.heading[j] != j:
      inc result

func statusLine*(
    t: Laid, p: Position, shown: seq[int], last: Option[Line], room: Room
): Line =
  ## The status line: the rows shown and how many there are, an arrow where there is more, the text's last line, and at
  ## the right how to see the keys; as wide as the room.
  let body = shown.filterIt(t.heading[it] != it)
  let all = count(t.counted(t.lines.high))
  let first = count(
    if body.len > 0:
      t.counted(body[0])
    else:
      0
  )
  let final = count(
    if body.len > 0:
      t.counted(body[^1])
    else:
      0
  )
  var arrows = ""
  if p.top > 0:
    arrows.add " ↑"
  if shown.len > 0 and shown[^1] < t.lines.high:
    arrows.add " ↓"
  if p.left > 0:
    arrows.add " ←"
  if t.widest(room) - p.left > room.columns:
    arrows.add " →"
  var l = ~"<hide {first}–{final} of {all}{arrows}>"
  if last.isSome:
    l.add ~" · " & last.get
  l.add ~"<fill><hide ? keys>"
  widened(@[l], room.columns - l.drawnWidth(room))[0].truncated(room.columns)

func page*(
    t: Laid, p: Position, last: Option[Line], room: Room, height: int, keys: bool
): seq[Line] =
  ## The page of a window `height` rows high and `room` wide at `p`: the lines (what stays, then what is in sight), blank
  ## rows after the end of the text, and the status line (or, with `keys`, the keys).
  let rows = rowsOf(height)
  let shown = t.shownLines(p.top, rows)
  for k in shown:
    result.add t.cut(k, p.left, room)
  while result.len < rows:
    result.add newSeq[Span]()
  result.add(
    if keys:
      keysLine.truncated(room.columns)
    else:
      t.statusLine(p, shown, last, room)
  )

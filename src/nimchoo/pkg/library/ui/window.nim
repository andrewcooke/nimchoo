## The window: a text larger than the terminal shown a window at a time, the keys moving it up and down and sideways
## (`pager`), with a status line at the bottom: the thing's place among those paged through (the summary's `n` and `p`),
## the section at the top of the window, which rows are shown, of how many, arrows where there is more, the sections
## below the window, and the text's last line (`done: 40 of 1,121 activities`); `?` shows the keys in its place.  What
## stays put: the text's title at the top; a table's headings under it when they have gone off the top and the table's
## rows are still shown; and a table's first column at the left when the window is scrolled sideways (the start of an
## activity: which row it is).  A line cut at an edge is marked there (`‹`, `›`).  A table is laid out at its natural
## width (nothing wrapped: the window scrolls instead), and a line or a table is widened to the window where it is
## narrower (`line.widened`: where it says, a table's gaps).  Pure: what a key does, where the window may be, and what a
## page holds; the drawing is `screen`'s.

import std/[options, sequtils, strutils]
import ../../../core/[keys, line, markup]
import ./units

{.push raises: [].}

const unbounded* = 1_000_000
  ## the columns of a room that wraps nothing: a table laid out at its natural width

type
  Laid* = object
    ## a text laid out for the window, with what the window needs to know of each line
    title*: Option[Line] ## at the top of the window, whatever is shown under it
    lines*: seq[Line]
    heading*: seq[Option[int]]
      ## of each line in a table with headings, the line of the headings (that line itself for the headings)
    sections*: seq[tuple[name: string, first: int]]
      ## the text's sections, if it has them, and the line each begins at, in order
    frozen*: seq[int]
      ## of each line, the columns at its left that stay when the window is scrolled sideways (a table's first column
      ## and the gap after it; 0: the line moves whole)

  LaidOut* = proc(room: Room): Laid {.closure, raises: [].}
    ## a text laid out for a room (as wide as the window), again when the window is resized

  Around* = object ## what the status line says beside where the window is
    place*: Option[tuple[at, count: int]]
      ## the text's place (from 0) among those the window pages through (the summary's things)
    last*: Option[Line] ## the text's last line (`done: 40 of 1,121 activities`)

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
    mvNext ## the next text (the summary's next thing)
    mvPrevious
    mvKeys ## the keys in place of the status line, until the next key
    mvQuit

const sideways* = 8
  ## the columns a key moves the window sideways (one at a time is too slow to be of use)

func keysLine*(paging: bool): Line =
  ## What `?` shows in place of the status line (`paging`: through texts, with `n` and `p`).
  let pages = (if paging: " · n p: the next, the previous" else: "")
  ~"<hide ↑ ↓ (k j): a line · ← → (h l): sideways · space PgDn, PgUp b: a page · Home End (g G): the ends{pages} · q: quit>"

func widenedTo(line: Line, room: Room): Line =
  ## The line as wide as the room where it says (`fill`), if it is narrower.
  let w = line.drawnWidth(room)
  if w < room.columns:
    widened(@[line], room.columns - w)[0]
  else:
    line

func textOf*(lines: seq[Line], room: Room): Laid =
  ## Lines of text: in no table, moving whole, each widened to the room where it says.
  Laid(
    lines: lines.mapIt(it.widenedTo(room)),
    heading: lines.mapIt(none(int)),
    frozen: lines.mapIt(0),
  )

func titled*(t: Laid, title: Line, room: Room): Laid =
  ## The text under a title (widened to the room where it says).
  result = t
  result.title = some(title.widenedTo(room))

func section*(t: Laid, name: string): Laid =
  ## The text as a section of its own.
  result = t
  result.sections = @[(name, 0)]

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
    lines: shown,
    heading: shown.mapIt(
      if headed:
        some(0)
      else:
        none(int)
    ),
    frozen: shown.mapIt(keep),
  )

func `&`*(a, b: Laid): Laid =
  ## One text after the other (the title the first's, if it has one).
  result = a
  if result.title.isNone:
    result.title = b.title
  result.lines.add b.lines
  result.frozen.add b.frozen
  for h in b.heading:
    result.heading.add(
      if h.isSome:
        some(h.get + a.lines.len)
      else:
        h
    )
  for (name, first) in b.sections:
    result.sections.add (name, first + a.lines.len)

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
    of 'n': mvNext
    of 'p': mvPrevious
    of '?': mvKeys
    of 'q', 'Q', '\x03': mvQuit
    else: mvStay
  of kkEnded:
    mvQuit
  of kkBackTab, kkOther, kkInterrupted:
    mvStay

func rowsOf*(t: Laid, height: int): int =
  ## How many lines of the text a window `height` rows high shows (the last row is the status line, the first the title
  ## if there is one).
  max(1, height - 1 - (if t.title.isSome: 1 else: 0))

func held(t: Laid, top: int): bool =
  ## Whether, with the window's first line at `top`, a table's headings stay above it (gone off the top, the table
  ## still shown).
  top < t.lines.len and t.heading[top].isSome and t.heading[top].get < top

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
  let rows = t.rowsOf(height)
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
  of mvStay, mvNext, mvPrevious, mvKeys, mvQuit:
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
    result.add t.heading[top].get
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

func isHeadings(t: Laid, k: int): bool =
  t.heading[k] == some(k)

func counted(t: Laid, k: int): int =
  ## How many of the text's lines up to `k` are not headings (the rows of a table, the lines of text).
  for j in 0 .. min(k, t.lines.high):
    if not t.isHeadings(j):
      inc result

func sectionAt(t: Laid, k: int): Option[string] =
  ## The section the line `k` is in.
  for (name, first) in t.sections:
    if first <= k:
      result = some(name)

func statusLine(
    t: Laid, p: Position, shown: seq[int], around: Around, room: Room
): Line =
  ## The status line: the text's place, the section at the top of the window, the rows shown and how many there are, an
  ## arrow where there is more, the sections below, the text's last line, and at the right how to see the keys; as wide
  ## as the room.
  let body = shown.filterIt(not t.isHeadings(it))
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
  var parts: seq[Line]
  if around.place.isSome:
    let (at, n) = around.place.get
    let shownAt = count(at + 1)
    let of0 = count(n)
    parts.add ~"<hide {shownAt}/{of0}>"
  if body.len > 0 and t.sectionAt(body[0]).isSome:
    let name = t.sectionAt(body[0]).get
    parts.add ~"<hide {name}>"
  parts.add ~"<hide {first}–{final} of {all}{arrows}>"
  if shown.len > 0:
    let below = t.sections.filterIt(it.first > shown[^1]).mapIt(it.name)
    if below.len > 0:
      let names = below.join(", ")
      parts.add ~"<hide below: {names}>"
  if around.last.isSome:
    parts.add around.last.get
  var l: Line
  for k, part in parts:
    if k > 0:
      l.add ~"<hide  · >"
    l.add part
  l.add ~"<fill><hide ? keys>"
  widened(@[l], room.columns - l.drawnWidth(room))[0].truncated(room.columns)

func page*(
    t: Laid, p: Position, around: Around, room: Room, height: int, keys: bool
): seq[Line] =
  ## The page of a window `height` rows high and `room` wide at `p`: the title, the lines (what stays, then what is in
  ## sight), blank rows after the end of the text, and the status line (or, with `keys`, the keys).
  if t.title.isSome:
    result.add t.title.get.asDrawn(room.marked).sliced(0, room.columns)
  let shown = t.shownLines(p.top, t.rowsOf(height))
  for k in shown:
    result.add t.cut(k, p.left, room)
  while result.len < max(1, height - 1):
    result.add newSeq[Span]()
  result.add(
    if keys:
      keysLine(around.place.isSome).truncated(room.columns)
    else:
      t.statusLine(p, shown, around, room)
  )

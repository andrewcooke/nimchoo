## The window: a text larger than the terminal shown a window at a time, the keys moving it up and down and sideways
## (`pager`), what fits in the window staying still when it is scrolled sideways (a line of text that fits, a table all
## of whose lines do: a table moves as one), with a status line at the bottom: the thing's place among those paged
## through (the summary's `n` and `p`), the section at the top of the window, which rows are shown, of how many, arrows
## where there is more, the sections below the window, and the text's last line (`done: 40 of 1,121 activities`); `?`
## shows the keys in its place.  What stays put: the text's title at the top; a table's headings under it when they have
## gone off the top and the table's rows are still shown; and a table's first column at the left when the window is
## scrolled sideways (the start of an activity: which row it is).  A line cut at an edge is marked there (`‹`, `›`).  A
## table is laid out at its natural width (nothing wrapped: the window scrolls instead), its gaps between columns a
## spring between `tabular.minGap` and `maxGap` spaces, fitted to the window (`tableOf`), and a line of text is widened
## to the window where it is narrower (`line.widened`: where it says; not as markup, `line.widens`).  A line is drawn
## once (`line.Drawn`, with its stand-ins), then cut and its edges marked.  Printed, a text is what the window would
## show were it as high as the text (to a terminal, as wide as it; with no terminal, as wide as the text: `boundless`,
## nothing wrapped nor widened), without its status line and marks (`whole`: `pager.showText`).  Pure: what a key does, where the window may be, and
## what a page holds; the drawing is `screen`'s.
##
## A text in sections (the summary's) can be folded: a folded section shows its headline only (`Section.kept`), its
## header marked `▸` (unfolded `▾`).  `Tab` and `Shift-Tab` move a focus from header to header (in `focus`, which is
## not seen without colour), the window moving to show it; `Enter` folds or unfolds the section in focus, `-` folds all and
## `+` unfolds all, the header in focus staying on its row.  The folds and the focus are by the sections' names, so that
## they are kept from one text to the next (`Folds`).

import std/[options, sequtils, sets, strutils]
import ../../../core/[keys, line, markup, tabular]
import ./units

{.push raises: [].}

type
  Laid* = object
    ## a text laid out for the window, with what the window needs to know of each line
    title*: Option[Line] ## at the top of the window, whatever is shown under it
    lines*: seq[Line]
    heading*: seq[Option[int]]
      ## of each line in a table with headings, the line of the headings (that line itself for the headings)
    sections*: seq[Section] ## the text's sections, if it has them, in order
    frozen*: seq[int]
      ## of each line, the columns at its left that stay when the window is scrolled sideways (a table's first column
      ## and the gap after it; 0: the line moves whole)
    tableWidth*: seq[Option[int]]
      ## of each line in a table, the table's width (its widest line), as a table moves sideways as one; none for a line
      ## of text

  LaidOut* = proc(room: Room): Laid {.closure, raises: [].}
    ## a text laid out for a room (as wide as the window), again when the window is resized

  Section* = object ## a part of a text, with a name, that can be folded
    name*: string
    first*: int ## the line it begins at
    kept*: seq[int]
      ## the lines it shows folded: its headline, its header (the line marked) first; those before it are shown too

  Folds* = object ## which sections are folded, and which has the focus, by name
    folded*: HashSet[string]
    focus*: Option[string] ## none: the first section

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
    mvPageOrNext
      ## a page down; the end already shown, the next text (`browse` decides which)
    mvTop
    mvEnd
    mvLeft
    mvRight
    mvNext ## the next text (the summary's next thing)
    mvPrevious
    mvFirst ## the first text
    mvLast
    mvFocusNext ## the focus to the next section's header
    mvFocusPrevious
    mvFold ## fold or unfold the section in focus
    mvFoldAll
    mvUnfoldAll
    mvKeys ## the keys in place of the status line, until the next key
    mvQuit

const sideways* = 8
  ## the columns a key moves the window sideways (one at a time is too slow to be of use)

func keysLine*(paging, folding: bool): Line =
  ## What `?` shows in place of the status line (`paging`: through texts, with `n` and `p`; `folding`: a text in
  ## sections).
  let pages =
    if paging:
      " · n p (Shift ← →), space at the end: the next, the previous · Shift Home End: the first, the last"
    else:
      ""
  let folds =
    if folding:
      " · Tab Shift-Tab: a section · Enter: fold it · - +: fold, unfold all"
    else:
      ""
  ~"<hide ↑ ↓ (k j): a line · ← → (h l): sideways · space PgDn, PgUp b: a page · Home End (g G): the ends{pages}{folds} · q Esc: quit>"

func widenedTo(line: Line, room: Room): Line =
  ## The line as wide as the room where it says (`fill`), if it is narrower and the room has a width.
  let w = line.drawnWidth(room)
  if room.widens and w < room.columns:
    widened(@[line], room.columns - w)[0]
  else:
    line

func textOf*(lines: seq[Line], room: Room): Laid =
  ## Lines of text: in no table, moving whole, each widened to the room where it says.
  Laid(
    lines: lines.mapIt(it.widenedTo(room)),
    heading: lines.mapIt(none(int)),
    frozen: lines.mapIt(0),
    tableWidth: lines.mapIt(none(int)),
  )

func titled*(t: Laid, title: Line, room: Room): Laid =
  ## The text under a title (widened to the room where it says).
  result = t
  result.title = some(title.widenedTo(room))

func section*(t: Laid, name: string, kept: seq[int]): Laid =
  ## The text as a section of its own, showing the lines `kept` when folded (one at least: its header first).
  doAssert kept.len > 0, "a section shows its header when folded"
  result = t
  result.sections = @[Section(name: name, first: 0, kept: kept)]

func firstGap(line: Line): int =
  ## The columns up to the end of the line's first gap between columns (its spaces, `fillStyle`, and the line between
  ## them in a lined table); 0 if it has none.
  var at = 0
  var inGap = false
  for s in line:
    let gap = anyStyle(fillStyle) in s.styles or s.text in ["│", "┼"]
    if inGap and not gap:
      return at
    inGap = inGap or anyStyle(fillStyle) in s.styles
    at += @[s].width
  if inGap: at else: 0

func tableOf*(lines: seq[Line], room: Room, headed: bool): Laid =
  ## The lines of a table (`ruled`, laid out as it is printed, at its natural width: `unbounded`), its first line its
  ## headings if `headed`, its first column staying.  In a window, its gaps (`fill`) are made to fit the room, as a
  ## spring: between `minGap` and `maxGap` spaces each, past which the window scrolls (too narrow) or the table grows
  ## no more (too wide).  Printed, or as markup, it is as it is.
  func isGap(s: Span): bool =
    anyStyle(fillStyle) in s.styles

  let widest = lines.mapIt(it.drawnWidth(room)).foldl(max(a, b), 0)
  let gaps = (if lines.len > 0: lines[0].filterIt(it.isGap) else: @[])
  let least = -gaps.mapIt(max(0, @[it].width - minGap)).foldl(a + b, 0)
    # (the most the gaps may lose: a lined table's, of one space, none)
  let most = gaps.len * (maxGap - printGap)
  let extra = (if room.widens: clamp(room.columns - widest, least, most)
  else: 0)
  let shown = (if extra != 0: widened(lines, extra) else: lines)
  let keep = (if shown.len > 0: firstGap(shown[0]) else: 0)
  let width = shown.mapIt(it.drawnWidth(room)).foldl(max(a, b), 0)
  Laid(
    tableWidth: shown.mapIt(some(width)),
    lines: shown,
    heading: shown.mapIt(
      if headed:
        some(0)
      else:
        none(int)
    ),
    frozen: shown.mapIt(keep),
  )

func whole*(t: Laid): seq[Line] =
  ## The text as it is printed: its title, then its lines (laid out in a `boundless` room: nothing wrapped or widened).
  (if t.title.isSome: @[t.title.get] else: @[]) & t.lines

func `&`*(a, b: Laid): Laid =
  ## One text after the other (the title the first's, if it has one).
  result = a
  if result.title.isNone:
    result.title = b.title
  result.lines.add b.lines
  result.frozen.add b.frozen
  result.tableWidth.add b.tableWidth
  for h in b.heading:
    result.heading.add(
      if h.isSome:
        some(h.get + a.lines.len)
      else:
        h
    )
  for s in b.sections:
    result.sections.add Section(
      name: s.name, first: s.first + a.lines.len, kept: s.kept.mapIt(it + a.lines.len)
    )

func moveOf*(k: Key, paging = false): Move =
  ## What a key does (`paging`: through texts, where space goes on to the next once the end of one is shown).
  case k.kind
  of kkUp:
    mvLineUp
  of kkDown:
    mvLineDown
  of kkLeft:
    (if k.shift: mvPrevious else: mvLeft)
  of kkRight:
    (if k.shift: mvNext else: mvRight)
  of kkPageUp:
    mvPageUp
  of kkPageDown:
    mvPageDown
  of kkHome:
    (if k.shift: mvFirst else: mvTop)
  of kkEnd:
    (if k.shift: mvLast else: mvEnd)
  of kkChar:
    case k.c
    of 'k':
      mvLineUp
    of 'j':
      mvLineDown
    of 'h':
      mvLeft
    of 'l':
      mvRight
    of ' ':
      (if paging: mvPageOrNext else: mvPageDown)
    of 'b':
      mvPageUp
    of 'g':
      mvTop
    of 'G':
      mvEnd
    of 'n':
      mvNext
    of 'p':
      mvPrevious
    of '\t':
      mvFocusNext
    of '\r', '\n':
      mvFold
    of '-':
      mvFoldAll
    of '+':
      mvUnfoldAll
    of '?':
      mvKeys
    of 'q', 'Q', '\x03', '\e':
      mvQuit
    else:
      mvStay
  of kkEnded:
    mvQuit
  of kkBackTab:
    mvFocusPrevious
  of kkOther, kkInterrupted:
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
  of mvPageDown, mvPageOrNext:
    top += page
  of mvTop:
    top = 0
  of mvEnd:
    top = t.lines.len
  of mvLeft:
    left -= sideways
  of mvRight:
    left += sideways
  of mvStay, mvNext, mvPrevious, mvFirst, mvLast, mvFocusNext, mvFocusPrevious, mvFold,
      mvFoldAll, mvUnfoldAll, mvKeys, mvQuit:
    discard
  Position(
    top: max(0, min(top, lastTop(t, rows))),
    left: max(0, min(left, t.widest(room) - room.columns)),
  )

func settled*(m: Move, p: Position, t: Laid, room: Room, height: int): Move =
  ## The move a key means where the window is: `mvPageOrNext` is a page down while there is more to see, and the next
  ## text once the end is shown.
  if m == mvPageOrNext and moved(p, mvPageDown, t, room, height) == p: mvNext else: m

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

func mark(text: string, covered, line: Drawn): Drawn =
  ## A mark that the line goes on past an edge, in place of the column `covered`: in that column's styles (the line's
  ## last, if the line has ended before it), so that it stays in the row's band (the selection, `alt`), and dim.
  let under =
    if covered.spans.len > 0:
      covered.spans[0].styles
    elif line.spans.len > 0:
      line.spans[^1].styles
    else:
      @[]
  Drawn(
    @[
      Span(
        text: text, styles: under.filterIt(string(it) != fillStyle) & @[styleName"hide"]
      )
    ]
  )

func cut(t: Laid, k, left: int, room: Room): Drawn =
  ## The line `k` as the window shows it, `left` columns along: its columns that stay, then those in sight; marked where
  ## it goes on past an edge.
  let l = t.lines[k].asDrawn(room.drawing)
  let n = l.width
  if t.tableWidth[k].get(n) <= room.columns:
    # (it fits: it stays, whatever the others do)
    return l
  let keep = (if t.frozen[k] < room.columns: t.frozen[k]
  else: 0)
  let start = keep + left # (the first column in sight after those that stay)
  let space = room.columns - keep
  var moving = l.sliced(start, start + space)
  if n > start + space: # (it goes on to the right)
    let edge = moving.sliced(space - 1, space)
    moving = moving.sliced(0, space - 1) & mark("›", edge, l)
  if left > 0 and n > keep: # (and to the left)
    moving = mark("‹", moving.sliced(0, 1), l) & moving.sliced(1, space)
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
  for s in t.sections:
    if s.first <= k:
      result = some(s.name)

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
  if room.widens:
    widened(@[l], room.columns - l.drawnWidth(room))[0]
  else:
    l

func page*(
    t: Laid, p: Position, around: Around, room: Room, height: int, keys: bool
): seq[Drawn] =
  ## The page of a window `height` rows high and `room` wide at `p`: the title, the lines (what stays, then what is in
  ## sight), blank rows after the end of the text, and the status line (or, with `keys`, the keys).
  if t.title.isSome:
    result.add t.title.get.asDrawn(room.drawing).sliced(0, room.columns)
  let shown = t.shownLines(p.top, t.rowsOf(height))
  for k in shown:
    result.add t.cut(k, p.left, room)
  while result.len < max(1, height - 1):
    result.add Drawn(newSeq[Span]())
  result.add (
    if keys:
      keysLine(around.place.isSome, t.sections.len > 0)
    else:
      t.statusLine(p, shown, around, room)
  )
    .asDrawn(room.drawing)
    .truncated(room.columns)

func focusOf(t: Laid, f: Folds): Option[string] =
  ## The section in focus: the one named, else the first (none: the text has no sections).
  if f.focus.isSome and t.sections.anyIt(it.name == f.focus.get):
    f.focus
  elif t.sections.len > 0:
    some(t.sections[0].name)
  else:
    none(string)

func header(t: Laid, name: string): int =
  ## The line of the section's header.
  for s in t.sections:
    if s.name == name:
      return s.kept[0]
  raiseAssert "no section " & name

func folded*(t: Laid, f: Folds): Laid =
  ## The text as the window shows it: the folded sections their headlines only, each header marked (`▸` folded, `▾`
  ## not) and the one in focus in `focus` (which, where there is no colour, is not seen).
  let focus = t.focusOf(f)
  var at = newSeq[Option[int]](t.lines.len)
    # (each line's place in the result, if it is shown)
  var owner = newSeq[Option[int]](t.lines.len)
  for i, s in t.sections:
    let ends = (if i < t.sections.high: t.sections[i + 1].first
    else: t.lines.len)
    for k in s.first ..< ends:
      owner[k] = some(i)
  result.title = t.title
  for k, l in t.lines:
    var line = l
    if owner[k].isSome:
      let s = t.sections[owner[k].get]
      let closed = s.name in f.folded
      if closed and k > s.kept[0] and k notin s.kept:
        continue
      if k == s.kept[0]:
        let focused = focus == some(s.name)
        let mark = (if closed: "▸" else: "▾")
        line = @[span(mark), span(" ")] & line
        if focused: # (the mark and the name, in em at the start of the header)
          line[0].styles.add styleName"focus"
          var k = 2 # (not the space between)
          while k < line.len and styleName"em" in line[k].styles:
            line[k].styles.add styleName"focus"
            inc k
    at[k] = some(result.lines.len)
    result.lines.add line
    result.frozen.add t.frozen[k]
    result.tableWidth.add t.tableWidth[k]
    result.heading.add(
      if t.heading[k].isSome and at[t.heading[k].get].isSome:
        at[t.heading[k].get]
      else:
        none(int)
    )
  for s in t.sections:
    result.sections.add Section(
      name: s.name,
      first: at[s.first].get,
      kept: s.kept.filterIt(at[it].isSome).mapIt(at[it].get),
    )

func refolded*(
    p: Position, f: Folds, m: Move, t: Laid, room: Room, height: int
): tuple[at: Position, folds: Folds] =
  ## Where the window is and what is folded after a move about sections (`t` unfolded): the focus moved, the window
  ## moved to show its header; or a fold, the header in focus staying on its row.  Other moves change nothing here.
  result = (p, f)
  let focus = t.focusOf(f)
  if focus.isNone:
    return
  let names = t.sections.mapIt(it.name)
  let n = names.find(focus.get)
  let before = t.folded(f)
  case m
  of mvFocusNext, mvFocusPrevious:
    let next = (if m == mvFocusNext: min(n + 1, names.high)
    else: max(n - 1, 0))
    result.folds.focus = some(names[next])
    let shown = t.folded(result.folds)
    let h = shown.header(names[next])
    let rows = shown.rowsOf(height)
    if h < p.top:
      result.at.top = h
    elif h >= p.top + rows:
      result.at.top = h - rows + 1
  of mvFold, mvFoldAll, mvUnfoldAll:
    result.folds.focus = focus
    case m
    of mvFold:
      if focus.get in f.folded:
        result.folds.folded.excl focus.get
      else:
        result.folds.folded.incl focus.get
    of mvFoldAll:
      result.folds.folded = names.toHashSet
    else:
      result.folds.folded.clear
    let row = before.header(focus.get) - p.top
    let shown = t.folded(result.folds)
    result.at.top = shown.header(focus.get) - row
  else:
    return
  result.at = moved(result.at, mvStay, t.folded(result.folds), room, height)

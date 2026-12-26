## A page of the window as it is drawn (`page`): the lines in sight, the cursor on its place, what Enter acts on and
## what is searched for marked, a mark where a line goes on past an edge, and under them the status line: the text's
## place among those paged through, the section at the top of the window, which rows are shown, of how many, an arrow
## each way there is more, the sections below, and the text's last line.  Pure.

import std/[options, sequtils, strutils, tables]
import ../../../core/[line, markup]
import ./[bindings, inset, keyhelp, laidout, matches, search, units, window]

{.push raises: [].}

type
  OwnKey* = object
    ## a key that does something of the text's own, the window staying as it is (`M` in a summary: a map of the thing)
    key*: char ## none of the window's (`moveOf`)
    does*: string ## what, for `?`: "a map of it, in the browser"
    act*: proc(): Line {.closure, raises: [].}
      ## do it; what to say of it, in the status line until the next key

  Around* = object ## what the status line says beside where the window is
    path*: seq[string]
      ## the texts the window came through to this one (the subjects of the summaries opened: `activities › climbs`);
      ## none: this is the first, and Esc quits
    place*: Option[tuple[at, count: int]]
      ## the text's place (from 0) among those the window pages through (the summary's things)
    last*: Option[Line] ## the text's last line (`done: 40 of 1,121 activities`)
    own*: seq[OwnKey] ## the keys of the text's own
    insets*: seq[Inset]
      ## the pictures of its thing, or of its rows', each shown and hidden by its key

const cursorStyle = styleName"cursor"
const matchStyle = styleName"match"
const jumpStyle = styleName"jump"
const sortStyle = styleName"sort"
const sortedStyle = styleName"sorted"

func marked(d: Drawn, place: Place, style: StyleName): Drawn =
  ## The drawn line with the place's columns in `style`, inside the styles round them all (a row's: the selection) and
  ## outside those within (`<cursor <fold => <em efforts>>`); a place that holds nothing, an empty span in the style.
  let inside = d.sliced(place.first, place.last).spans
  var round = (if inside.len > 0: inside[0].styles else: @[])
  for s in inside:
    var n = 0
    while n < min(round.len, s.styles.len) and round[n] == s.styles[n]:
      inc n
    round.setLen(n)
  var middle = inside.mapIt(
    Span(text: it.text, styles: round & style & it.styles[round.len ..^ 1])
  )
  if middle.len == 0:
    middle = @[Span(styles: @[style])]
  Drawn(d.sliced(0, place.first).spans & middle & d.sliced(place.last, d.width).spans)

func withCursor(d: Drawn, place: Place, drawing: Drawing): Drawn =
  ## The drawn line with the cursor on the place: in colour, its columns in `cursor`; without colour, between
  ## brackets, in the columns kept for them before and after (`tabular.plainLead`, `plainMinGap`).
  case drawing
  of dwColour:
    d.marked(place, cursorStyle)
  of dwPlain:
    d.sliced(0, max(0, place.first - 1)) & Drawn(@[span("[")]) &
      d.sliced(place.first, place.last) & Drawn(@[span("]")]) &
      d.sliced(place.last + 1, d.width)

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

func targeted(
    t: Folded, k: int, places: seq[Place], choices: Choices, d: Drawn
): Drawn =
  ## The drawn line `k` with the cells Enter acts on marked, over their whole cells (`places`), padding too: the cell
  ## that names a thing in `jump` (on its row's first line), and a headline's item that opens one, each heading that
  ## sorts in `sort`, and the one its table is sorted by in `sorted` too (`<sorted <sort gain>>`).
  result = d
  let h = t.headedOf(k)
  for n, item in h.items:
    if item.jump.isSome and n + 1 < places.len:
      result = result.marked(places[n + 1], jumpStyle)
  let i = t.lines[k].table
  if i.isNone:
    return
  let table {.cursor.} = t.tables[i.get]
  let tb {.cursor.} = table.at
  if tb.things.isSome and t.lines[k].row >= 0 and t.lines[k].first and
      tb.things.get.column < places.len:
    result = result.marked(places[tb.things.get.column], jumpStyle)
  elif tb.sorts.isSome and table.heading == some(k):
    let name = tb.sorts.get.name
    let by =
      (if name in choices.sorted: choices.sorted.getOrDefault(name).column
      else: -1)
    for c in tb.sorts.get.columns:
      if c.column < places.len:
        if c.column == by:
          result = result.marked(places[c.column], sortedStyle)
        result = result.marked(places[c.column], sortStyle)

func cut(
    t: Folded,
    k: int,
    line: Line,
    left: int,
    room: Room,
    places: seq[Place],
    choices: Choices,
    cursor = none(Place),
    wanted = "",
): Drawn =
  ## The line `k` (its text now `line`) as the window shows it, `left` columns along: its columns that stay, then those
  ## in sight; its cells that Enter acts on marked (`targeted`), what is searched for (`wanted`) in `match`, and the
  ## cursor, if it is on it; marked where it goes on past an edge.
  let drawn = line.asDrawn(room.drawing)
  var targets = t.targeted(k, places, choices, drawn)
  for p in places:
    for m in drawn.matchesIn(p, wanted):
      targets = targets.marked(m, matchStyle)
  let l =
    if cursor.isSome:
      targets.withCursor(cursor.get, room.drawing)
    else:
      targets
  let n = l.width
  if max(n, t.widths[k]) <= room.columns:
    # (it fits, as its table or drawing does: it stays, whatever the others do)
    return l
  let frozen = t.frozen(k)
  let keep = (if frozen < room.columns: frozen else: 0)
  let start = keep + left # (the first column in sight after those that stay)
  let space = room.columns - keep
  var moving = l.sliced(start, start + space)
  if n > start + space: # (it goes on to the right)
    let edge = moving.sliced(space - 1, space)
    moving = moving.sliced(0, space - 1) & mark("›", edge, l)
  if left > 0 and n > keep: # (and to the left)
    moving = mark("‹", moving.sliced(0, 1), l) & moving.sliced(1, space)
  l.sliced(0, keep) & moving

func counted(t: Folded, k: int): int =
  ## How many of the text's lines up to `k` are not headings (the rows of a table, the lines of text).
  for j in 0 .. min(k, t.lines.high):
    if not t.isHeadings(j):
      inc result

func statusLine(
    t: Folded,
    p: Position,
    shown: seq[int],
    slide: int,
    around: Around,
    room: Room,
    found: Option[Line],
): Line =
  ## The status line: what is searched for (`found`), the text's place, the section at the top of the window, the rows
  ## shown and how many there are, an arrow where there is more (sideways, of the `slide` that the keys move), the
  ## sections below, the text's last line, and at the right how to see the keys; as wide as the room.
  let body = shown.filterIt(it >= t.firstUnder(p.top, room) and not t.isHeadings(it))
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
  if p.leftOf(slide) > 0:
    arrows.add " ←"
  if t.widest[slide] - p.leftOf(slide) > room.columns:
    arrows.add " →"
  var parts: seq[Line]
  if found.isSome:
    parts.add found.get
  if around.path.len > 0:
    let path = around.path.join(" › ")
    parts.add ~"<hide {path}>"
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

func foundLine(s: Search, t: Folded, cursor: Option[Cursor]): Line =
  ## What the status line says of a search: the text (the end of it marked while it is typed), how many matches there
  ## are, and which the cursor is on.
  let ending = (if s.typing: "_" else: "")
  let asked = "/" & s.text & ending
  let at = s.hits.find(s.placeIn(t, cursor))
  let n = count(s.hits.len)
  if s.text.searchable.len == 0:
    ~"{asked}"
  elif s.hits.len == 0:
    ~"{asked} <hide not found>"
  elif at >= 0:
    let k = count(at + 1)
    ~"{asked} <hide {k} of {n}>"
  else:
    ~"{asked} <hide {n} found>"

func page*(
    s: Showing,
    p: Position,
    around: Around,
    room: Room,
    cursor = none(Cursor),
    search = none(Search),
): seq[Drawn] =
  ## The page of a window of `room` at `p`: the lines (what stays, then what is in sight, the cursor on its place, what
  ## `search` looks for in `match`), blank rows after the end of the text, and the status line.
  let t {.cursor.} = s.folded
  let shown = t.shownLines(p.top, room)
  let wanted = (if search.isSome: search.get.text.searchable else: "")
  for k in shown:
    let place =
      if cursor.isSome and cursor.get.line == k:
        some(s.places[k][cursor.get.column])
      else:
        none(Place)
    let left = p.leftOf(t.slideOf(k))
    result.add t.cut(
      k, t.lineSeen(k, left, room), left, room, s.places[k], s.choices, place, wanted
    )
  while result.len < room.textRows:
    result.add Drawn(newSeq[Span]())
  let found =
    if search.isSome:
      some(search.get.foundLine(t, cursor))
    else:
      none(Line)
  let status =
    if search.isSome and search.get.typing:
      found.get & ~"<hide  · Enter: keep it · Esc: back>"
    else:
      t.statusLine(p, shown, t.slideAt(cursor, shown), around, room, found)
  result.add status.asDrawn(room.drawing).truncated(room.columns)

func helpOf*(s: Showing, around: Around, searching: bool): Help =
  ## What the keys do on the text (`keyhelp`).
  if around.place.isSome:
    result.here.incl hrPages
  if s.folded.sections.len > 0:
    result.here.incl hrSections
  if s.folded.tables.anyIt(it.at.things.isSome):
    result.here.incl hrNames
  if s.folded.tables.anyIt(it.at.sorts.isSome):
    result.here.incl hrSorts
  if around.path.len > 0:
    result.here.incl hrBack
  if searching:
    result.here.incl hrSearch
  if s.folded.hasOverview:
    result.here.incl hrOverview
  result.own =
    around.insets.mapIt((it.key, it.does & ": show it, hide it")) &
    around.own.mapIt((it.key, it.does))

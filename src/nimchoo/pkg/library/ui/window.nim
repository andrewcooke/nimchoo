## The window: a text larger than the terminal shown a window at a time, the keys moving it up and down and sideways
## (`pager`), each section sideways on its own (`h` and `l` that of the cursor), what fits in the window staying still
## (a line of text that fits, a table all of whose lines do: a table moves as one), with a status line at the bottom:
## the thing's place among those paged through (the summary's `n` and `p`), the section at the top of the window, which
## rows are shown, of how many, arrows where there is more, the sections below the window, and the text's last line
## (`done: 40 of 1,121 activities`); `?`  shows the keys in a box over the page (`keyhelp`).  What stays put: a section
## with a picture (a ride's profile) at the top, over the sections after it whose rows are about parts of the picture,
## unless it is too high (`laidout.Hold`), the part that the cursor's row is about marked on it, and in the middle, and
## moved by `←` and `→` from its overview (its sparkline: `laidout.Overview`); a table's headings at the top when they
## have gone off it and the table's rows are still shown; and a table's first column at the left when the window is
## scrolled sideways (the start of an activity: which row it is).  A line cut at an edge is marked there (`‹`, `›`).  A
## table is laid out at its natural width (nothing wrapped: the window scrolls instead), its gaps between columns a
## spring between `tabular.minGap` (`plainMinGap` without colour) and `maxGap` spaces, fitted to the window
## (`laidout.tableOf`), and a line of text is widened to the window where it is narrower (`line.widened`: where it says,
## `line.widens`).  A line is drawn once (`line.Drawn`, with its stand-ins), then cut and its edges marked.  Printed, a
## text is what the window would show were it as high as the text (to a terminal, as wide as it; with no terminal, as
## wide as the text: `boundless`, nothing wrapped nor widened), without its status line and marks (`whole`:
## `pager.showText`).  Pure: what a key does, where the window may be, and what a page holds; the drawing is `screen`'s.
##
## A cursor moves over the text as over a spreadsheet (`View`, `stepped`): its places are the cells of the tables (the
## headings' too; a row wrapped over lines has its cells on its first), the sections' headers (their mark and name, then
## the rest of the line), and each line of text that holds any, whole, but the title (which scrolls with the text)
## (`laidout.placesOf`), and it is always on the screen.  The arrows move it (the mouse's wheel is `↑` and `↓`): `←` `→`
## a cell along the row, the window first scrolling through a cell that goes on past its edge, and at the row's end on
## while the line does (`along`), `↑` `↓` to the nearest place that way, the window scrolling a line at a time over
## lines with none (blank); the window follows it, to show the cursor's place whole with its brackets (`extent`, in
## `sight`), or, if the place is wider than the window, the point where the cursor came in: its start going right, its
## end going left, where it wants to be going up and down.  The other keys scroll the window, and the cursor is pushed
## along by its edge.  Going up and down (and pushed to another line), the cursor keeps where it wants to be across the
## lines, as an editor's does (`View.goal`): on each line it is on the place nearest to that column, so that it goes
## back to the right in a table after a header or a narrower table took it left; any other move of the cursor makes
## where it is where it wants to be.  In colour (and as markup) the cursor's place is in `cursor`; without colour it is
## in brackets, in the columns kept for them (`tabular.plainLead`, `plainMinGap`).  The cursor is drawn as a page is
## (`page`), on the line it is on, never kept in the text: the text as shown (`Showing`: folded, its places found) is
## made again only when the text is laid out again or its folds change, not as the cursor moves.
##
## A text in sections (the summary's) shows each in one of three states (`laidout.Fold`): folded, its headline only
## (`laidout.Section.kept`), its header marked `+`; its selected rows, marked `-`; or all, marked `=` (the marks in
## `fold`: more shown as they go).  A section with nothing to select (not `laidout.Section.selectable`: no table of
## things that a selection holds) has two, folded and shown, `+` and `-`.  A section opens on its selected rows (all, in
## the text of `--all`: `laidout.Choices.all`).  `Tab` and `Shift-Tab` move the cursor from header to header; `Enter` on
## a header's name steps its section on (folded, the selected, all, folded), `=` shows the section the cursor is in a
## step more and `-` a step less, `+` and `_` every section; the text is laid out again (`LaidAs`: a section showing its
## selected has only those laid out) and the cursor stays on its row, or goes to its section's header if that is not
## shown now.  The states chosen are kept by the sections' names from one text to the next (`Choices`); the cursor
## starts at the first place in sight of each text.
##
## A table may say what its rows show (`laidout.Things`: climbs, named in its first column); the cell that names a thing
## is in `jump`, and Enter on it opens that thing among the selection of its kind if its section shows the selected
## (`-`), among all of them if it shows all (`=`); a headline's item may also be in `jump`, opening what it says
## (`laidout.Jump`: a thing, among the selection or all): `opening`, which what shows the text acts on (`pager.browse`,
## the summary).  A table may also say which of its headings sort it (`laidout.TableSorts`), in `sort`: Enter on one, or
## on a cell under it (the cursor following its row), sorts the table by it, the better first, and again the worse
## (`Choices.sorted`, by the table's name, kept from text to text like the sections' states; the text is laid out again
## in that order: `LaidAs`), and a name opened from a table sorted by a key of its subject opens in that order
## (`Opening.sort`).  Esc and Backspace go back to the text before (`Around.path`, shown at the start of the status
## line), and quit at the first.
##
## The text it moves over is laid out by `laidout` (a tree of sections, text and tables), and shown as `laidout.Folded`:
## this module is what the keys do to the window and the cursor, and what a page draws.

import std/[options, sequtils, tables]
import ../../../core/line
import ./[bindings, inset, laidout]

{.push raises: [].}

type
  Cursor* = tuple[line, column: int]
    ## where the cursor is, in the text as shown (folded): the line of a place (a header's, or a row's first) and which
    ## of its places, from the left (0 on a header)

  Opening* = object ## what Enter on a thing's name opens
    thing*: Thing
    sort*: Option[tuple[key: string, reversed: bool]]
      ## the order of its table, if it is sorted by a key of the thing's subject (`SortColumn.key`)
    all*: bool
      ## among all the things of its kind (its section shows all, or a headline's item says so); otherwise among the
      ## selection (it shows the selected)

  Showing* = ref object
    ## a text as the window shows it, made again only when the text or its folds change (`showingOf`) or what is shown
    ## on its picture does (`pointed`), and shared by every view of it, never changed: the cursor and the window's
    ## position are in its lines; the cursor is drawn on a page as it is drawn (`page`), never kept in it
    laid*: LaidAs ## how it is laid out
    choices*: Choices
    folded*: Folded ## as shown, its sections folded as `choices` says
    places*: seq[seq[Place]]
      ## of each of its lines, the places of the cursor on it, from the left

  View* = object
    ## a text in the window: where the window is on it, and where the cursor is
    showing*: Showing
    at*: Position
    cursor*: Option[Cursor] ## none: there is no place in sight
    goal*: Option[int]
      ## the column, as drawn, that the cursor wants to be at, kept as it goes up and down (`upDown`, `pushed`) and
      ## met as nearly as each line allows (`nearest`); none: where it is (its place's start)

  Position* = object ## where the window is on the text
    top*: int
      ## the first line shown (the lines that stay at the top cover those of the text there: `heldAt`)
    lefts*: seq[int]
      ## the first column shown (right of the column that stays) of each of the text's slides (`laidout.slideOf`: a
      ## section moves sideways on its own); those not given, 0

const sideways* = 8
  ## the columns a key moves the window sideways (one at a time is too slow to be of use)

func heldAt(t: Folded, top: int, room: Room): seq[int] =
  ## The lines that stay at the top of a window whose first line is `top`, over those of the text there: the section
  ## that stays above those that point into its picture (`laidout.Hold`), pushed off by the end of the last of them;
  ## then a table's headings, once they have gone off it, while a row of the table shows under them.
  if t.hold.isSome:
    let h = t.hold.get
    if top in h.lines.a + 1 .. h.last:
      let shown = min(h.lines.len, h.last - top + 1)
      result = toSeq(h.lines.b - shown + 1 .. h.lines.b)
  let first = top + result.len # (the first line they leave in sight)
  if result.len + 1 < room.textRows and first + 1 < t.lines.len:
    let h = t.heading(first)
    if h.isSome and h.get < first and t.heading(first + 1) == h:
      result.add h.get

func firstUnder*(t: Folded, top: int, room: Room): int =
  ## The first line of the text in sight under those that stay.
  top + t.heldAt(top, room).len

func shownLines*(t: Folded, top: int, room: Room): seq[int] =
  ## The lines a page shows, by their place in the text: those that stay, then the text's under them.
  result = t.heldAt(top, room)
  for k in top + result.len ..< min(top + room.textRows, t.lines.len):
    result.add k

func lastTop(t: Folded, room: Room): int =
  ## The furthest the window's first line goes: the last line shown at the bottom.
  max(0, t.lines.len - room.textRows)

func pageDown(t: Folded, top: int, room: Room): int =
  ## The window's first line a page down: the last line in sight becomes the first under those that stay.
  let last = top + room.textRows - 1
  result = min(last, t.lines.high)
  while result > top + 1 and t.firstUnder(result, room) > last:
    dec result
  result = max(result, top + 1)

func pageUp(t: Folded, top: int, room: Room): int =
  ## The window's first line a page up: the first line in sight under those that stay becomes the last.
  min(top - 1, t.firstUnder(top, room) - room.textRows + 1)

func leftOf*(p: Position, slide: int): int =
  ## The first column shown of the slide.
  if slide < p.lefts.len:
    p.lefts[slide]
  else:
    0

func slidTo(p: Position, slide, left: int): Position =
  ## The window with the slide at `left`.
  result = p
  result.lefts.setLen(max(p.lefts.len, slide + 1))
  result.lefts[slide] = left

func moved*(p: Position, m: Move, t: Folded, room: Room, slide = 0): Position =
  ## Where the window is after the move, for a window of `room`: never before the start of the text, nor so far down or
  ## right that the window shows less than it could.  Sideways, only the `slide` moves.
  var top = p.top
  var left = p.leftOf(slide)
  case m
  of mvLineUp:
    top -= 1
  of mvLineDown:
    top += 1
  of mvPageUp:
    top = t.pageUp(top, room)
  of mvPageDown, mvPageOrNext:
    top = t.pageDown(top, room)
  of mvTop:
    top = 0
  of mvEnd:
    top = t.lines.len
  of mvLeft:
    left -= sideways
  of mvRight:
    left += sideways
  of mvStay, mvNext, mvPrevious, mvFirst, mvLast, mvHeaderNext, mvHeaderPrevious,
      mvEnter, mvBack, mvSectionLess, mvSectionMore, mvShowLess, mvShowMore, mvKeys,
      mvWider, mvCloser, mvSearch, mvMatchNext, mvMatchPrevious, mvQuit, mvCellUp,
      mvCellDown, mvCellLeft, mvCellRight:
    discard
  let slid = p.slidTo(slide, left)
  Position(
    top: max(0, min(top, t.lastTop(room))),
    lefts: toSeq(0 .. t.widest.high).mapIt(
        max(0, min(slid.leftOf(it), t.widest[it] - room.columns))
      ),
  )

func settled*(m: Move, p: Position, t: Folded, room: Room): Move =
  ## The move a key means where the window is: `mvPageOrNext` is a page down while there is more to see, and the next
  ## text once the end is shown.
  if m == mvPageOrNext and moved(p, mvPageDown, t, room).top == p.top: mvNext else: m

func fits*(lines: seq[Line], last: Option[Line], room: Room, height: int): bool =
  ## Whether the text as printed, its last line and the prompt after them fit a window `height` rows high and `room`
  ## wide, so that it is printed as it is, with no window.
  var n = lines.len + 1 # (the prompt)
  if last.isSome:
    inc n
  n <= height and lines.allIt(it.drawnWidth(room) <= room.columns)

func sectionAt*(t: Folded, k: int): Option[string] =
  ## The section the line `k` is in.
  if t.lines[k].section.isSome:
    some(t.sections[t.lines[k].section.get].name)
  else:
    none(string)

func slideAt*(t: Folded, cursor: Option[Cursor], shown: seq[int]): int =
  ## The slide that the keys move sideways: the cursor's, or with none that of the first line shown.
  if cursor.isSome:
    t.slideOf(cursor.get.line)
  elif shown.len > 0:
    t.slideOf(shown[0])
  else:
    0

func showingOf(laid: LaidAs, folds: Choices, room: Room): Showing =
  ## The text as the window shows it, laid out for the room and the folds, and the places of the cursor on it.
  let folded = laid(room, folds).folded(folds, room)
  Showing(laid: laid, choices: folds, folded: folded, places: folded.placesOf(room))

func linesDown*(m: Move, room: Room): int =
  ## How many lines down (or up, below 0) a move takes a text that has no cursor; 0: it is not such a move.
  case m
  of mvLineUp, mvCellUp:
    -1
  of mvLineDown, mvCellDown:
    1
  of mvPageUp:
    -room.textRows
  of mvPageDown, mvPageOrNext:
    room.textRows
  of mvStay, mvCellLeft, mvCellRight, mvTop, mvEnd, mvLeft, mvRight, mvNext, mvPrevious,
      mvFirst, mvLast, mvHeaderNext, mvHeaderPrevious, mvEnter, mvBack, mvSectionLess,
      mvSectionMore, mvShowLess, mvShowMore, mvSearch, mvMatchNext, mvMatchPrevious,
      mvKeys, mvWider, mvCloser, mvQuit:
    0

func inSight(t: Folded, p: Position, room: Room): seq[int] =
  t.shownLines(p.top, room)

func moving(t: Folded, k: int, room: Room): Option[int] =
  ## If the line `k` moves when the window is scrolled sideways (it does not fit), the columns at its left that stay.
  if t.widths[k] <= room.columns:
    return none(int)
  let frozen = t.frozen(k)
  some(if frozen < room.columns: frozen else: 0)

func sight(keep, left: int, room: Room): Slice[int] =
  ## Of a line that moves sideways (`moving`: `keep` columns at its left stay), the columns as drawn that are in sight
  ## with the window `left` columns along, past those that stay: scrolled, from the first after them and the edge's
  ## `‹` over it; up to the last but one (the last is the `›` of a line that goes on).
  (if left > 0: keep + left + 1 else: 0) .. left + room.columns - 2

func extent(place: Place): Slice[int] =
  ## The columns a place takes with the cursor on it: its own, and its brackets either side (drawn without colour, and
  ## kept in sight in colour too, so that the cursor's place does not move when the colours go).
  place.first - 1 .. place.last

func whollyShown(t: Folded, k: int, place: Place, left: int, room: Room): bool =
  ## Whether the place on the line `k` is in sight whole, its brackets too (`extent`), with the window `left` columns
  ## along (`sight`); a place in the columns that stay always is.
  let keep = t.moving(k, room)
  if keep.isNone or place.last <= keep.get:
    return true
  let (seen, needs) = (sight(keep.get, left, room), place.extent)
  needs.a >= seen.a and needs.b <= seen.b

func partlyShown(t: Folded, k: int, place: Place, left: int, room: Room): bool =
  ## Whether some of the place on the line `k` is in sight, with the window `left` columns along (`sight`).
  let keep = t.moving(k, room)
  if keep.isNone or place.last <= keep.get:
    return true
  let seen = sight(keep.get, left, room)
  place.first <= seen.b and place.last - 1 >= seen.a

func nearest(places: seq[Place], column: int): int =
  ## Of the places of a line, the one holding `column`, or else the nearest to it (the left of two as near).
  doAssert places.len > 0, "a line with a place"
  func distance(p: Place): int =
    if column < p.first:
      p.first - column
    elif column >= p.last:
      column - p.last + 1
    else:
      0

  places.mapIt(it.distance).minIndex

func wanted(v: View): Option[int] =
  ## The column the cursor wants to be at: its goal, else its place's start; none without a cursor (or one no longer on
  ## a place of the text).
  if v.goal.isSome:
    return v.goal
  if v.cursor.isNone:
    return
  let (line, column) = v.cursor.get
  let places {.cursor.} = v.showing.places
  if line < places.len and column < places[line].len:
    some(places[line][column].first)
  else:
    none(int)

func followed*(v: View, room: Room, point = none(int)): View =
  ## The view moved, as little as it can, to show the cursor: its line, then its place on it, whole (`extent`); a place
  ## wider than the window, at `point` (a column in it: where the cursor came in, as `along` and `upDown` say), from
  ## its start if that is the point or none is given, to its end if that is.
  result = v
  if v.cursor.isNone:
    return
  let t {.cursor.} = v.showing.folded
  let (line, column) = v.cursor.get
  if line notin t.inSight(result.at, room):
    if line < t.firstUnder(result.at.top, room):
      result.at.top = line
      while result.at.top > 0 and line notin t.inSight(result.at, room):
        dec result.at.top # (from under the lines that stay)
    else:
      result.at.top = line - room.textRows + 1
  let place = v.showing.places[line][column]
  let slide = t.slideOf(line)
  let left = result.at.leftOf(slide)
  let keep = t.moving(line, room)
  if keep.isSome and not t.whollyShown(line, place, left, room):
    let needs = place.extent
    let seen = sight(keep.get, left, room)
    let atLeft = proc(c: int): int = # (the window with the column `c` first in sight)
      c - 1 - keep.get
    let atRight = proc(c: int): int = # (with the column `c` last in sight)
      c + 2 - room.columns
    let p = point.get(place.first).clamp(place.first, max(place.first, place.last - 1))
    let to =
      if needs.len <= room.columns - keep.get - 2: # (it fits: as little as it can)
        if needs.a < seen.a:
          atLeft(needs.a)
        else:
          atRight(needs.b)
      elif p == place.first: # (wider than the window: from where it came in)
        atLeft(needs.a)
      elif p == place.last - 1:
        atRight(needs.b)
      elif p < seen.a:
        atLeft(p)
      elif p > seen.b:
        atRight(p)
      else:
        left
    result.at = result.at.slidTo(slide, max(0, to))
  result.at = moved(result.at, mvStay, t, room)

func pushed*(v: View, room: Room): View =
  ## The view with the window where it may be (`moved`) and the cursor in sight: pushed by the window's edge to the
  ## nearest place still in sight (a row, not the headings held above), in the same column if some of it is in sight
  ## (or the nearest in sight on its line); the first place in sight if it had none, or if the text changed under it;
  ## none if no place is in sight.
  result = v
  let t {.cursor.} = v.showing.folded
  let places {.cursor.} = v.showing.places
  result.at = moved(v.at, mvStay, t, room)
  let under = t.firstUnder(result.at.top, room)
  let on = (if v.cursor.isSome: v.cursor.get.line else: -1)
  let lines = t.inSight(result.at, room).filterIt(
      places[it].len > 0 and (it >= under or it == on)
    )
    # (a line that stays only if the cursor is on it: pushed, it goes to the first under them)
  if lines.len == 0:
    result.cursor = none(Cursor)
    result.goal = none(int)
    return
  let valid =
    v.cursor.isSome and v.cursor.get.line < places.len and
    v.cursor.get.column < places[v.cursor.get.line].len
  let line =
    if not valid:
      lines[0]
    elif v.cursor.get.line in lines:
      v.cursor.get.line
    elif v.cursor.get.line < under:
      lines[0]
    else:
      lines[^1]
  let here = places[line]
  let moved = valid and line != v.cursor.get.line
  let want = v.wanted # (some: the cursor is on a place, `valid`)
  var column =
    if not valid:
      0
    elif moved:
      here.nearest(want.get)
    else:
      min(v.cursor.get.column, here.high)
  let left = result.at.leftOf(t.slideOf(line))
  if not t.partlyShown(line, here[column], left, room):
    let seen = toSeq(0 .. here.high).filterIt(t.partlyShown(line, here[it], left, room))
    if seen.len > 0:
      column = seen[seen.mapIt(abs(it - column)).minIndex]
  result.cursor = some((line, column))
  result.goal =
    if moved:
      want # (pushed to another line: it still wants to be where it did)
    elif valid and column == v.cursor.get.column:
      v.goal
    else:
      none(int) # (pushed along its line, or put on a text that changed: where it is)

func about(v: View): Option[About] =
  ## What the cursor's row is about on the text's picture, if it says.
  if v.cursor.isSome:
    v.showing.folded.aboutOf(v.cursor.get.line)
  else:
    none(About)

func pointing*(v: View, room: Room): Pointed =
  ## What the cursor's row says to a picture (`inset`).
  result.about = v.about
  if v.cursor.isSome:
    result.thing = v.showing.folded.thingOf(v.cursor.get.line)
  if result.about.isSome or result.thing.isSome:
    let t {.cursor.} = v.showing.folded
    let line = v.cursor.get.line
    let things {.cursor.} = t.tables[t.lines[line].table.get].at.things
    let column = (if things.isSome: things.get.column else: 0)
    let place = v.showing.places[line][column]
    result.name = t.lines[line].line
      .asDrawn(room.drawing)
      .sliced(place.first, place.last).spans.stripped.Drawn

func listed*(v: View, subject: string): Behind =
  ## The things of the subject that the text lists, as its sections are shown (`laidout.listed`).
  v.showing.folded.listed(v.showing.choices, subject)

func titleOf*(v: View, room: Room): Drawn =
  ## The text's first line, which is its title if it has one.
  v.showing.folded.lines[0].line.asDrawn(room.drawing)

func pointed*(v: View, room: Room): View =
  ## The view with what the cursor's row is about shown on the text's picture, if that is not what is there: the picture
  ## drawn again, and moved sideways so that it is in the middle (or as near as the ends of the picture allow); with
  ## nothing to show, what was in the middle stays there, whatever the picture's scale.
  let about = v.about
  let was {.cursor.} = v.showing.folded
  if about == was.chosen:
    return v
  result = v
  result.showing = Showing(
    laid: v.showing.laid,
    choices: v.showing.choices,
    folded: was.choosing(about, room),
    places: v.showing.places,
      # (a picture holds none but its overview, which stays as it is)
  )
  let t {.cursor.} = result.showing.folded
  for k, l in t.lines:
    if l.picture.isSome and l.still: # (not its overview, which does not move)
      let slide = t.slideOf(k)
      let left =
        if l.inSight.isSome:
          (l.inSight.get.a + l.inSight.get.b + 1 - room.columns) div 2
        elif t.widths[k] == was.widths[k]:
          v.at.leftOf(slide)
        else:
          (2 * v.at.leftOf(slide) + room.columns) * t.widths[k] div (2 * was.widths[k]) -
            room.columns div 2
      result.at = moved(v.at.slidTo(slide, left), mvStay, t, room)
      return

func opened*(laid: LaidAs, folds: Choices, room: Room): View =
  ## A text in the window: at its top, its sections as `folds` says, the cursor at the first place in sight.
  View(showing: showingOf(laid, folds, room)).pushed(room).pointed(room)

func resized*(v: View, room: Room): View =
  ## The view on its text laid out again for a window resized: the cursor stays where it was, and the window moves, as
  ## little as it can, to keep it in sight.
  var w = v
  w.showing = showingOf(v.showing.laid, v.showing.choices, room)
  if v.cursor.isSome:
    let (line, column) = v.cursor.get
    if line < w.showing.places.len and column < w.showing.places[line].len:
      w = w.followed(room)
  w.pushed(room).pointed(room)

func opening*(v: View): Option[Opening] =
  ## What Enter opens where the cursor is: on a cell naming a thing, that thing, among all of its kind if its section
  ## shows all (or it is in none), otherwise among the selection; on a headline's item that jumps, what it says; none
  ## elsewhere.
  if v.cursor.isNone:
    return
  let t {.cursor.} = v.showing.folded
  let (line, column) = v.cursor.get
  let h = t.headedOf(line)
  if h.title.len > 0:
    if column >= 1 and column - 1 < h.items.len and h.items[column - 1].jump.isSome:
      let j = h.items[column - 1].jump.get
      return some(Opening(thing: j.thing, all: j.all))
    return
  let thing = t.thingOf(line)
  if thing.isNone:
    return
  let tb {.cursor.} = t.tables[t.lines[line].table.get].at # (a thing is a table's)
  if tb.things.get.column != column:
    return
  let owner = t.lines[line].section
  result = some(
    Opening(
      thing: thing.get,
      all:
        tb.things.get.all or owner.isNone or
        v.showing.choices.foldOf(t.sections[owner.get]) == fdAll,
    )
  )
  let sorts {.cursor.} = tb.sorts
  if sorts.isSome and sorts.get.name in v.showing.choices.sorted:
    let sorted = v.showing.choices.sorted.getOrDefault(sorts.get.name)
    for c in sorts.get.columns:
      if c.column == sorted.column and c.key.isSome:
        result.get.sort = some((c.key.get, sorted.reversed))

func sortingAt(v: View): Option[tuple[name: string, column: int]] =
  ## The table and the column the cursor is on, if that column sorts: its heading, or a cell of it (but a name that
  ## opens: `opening` wins).
  if v.cursor.isNone or v.opening.isSome:
    return
  let t {.cursor.} = v.showing.folded
  let (line, column) = v.cursor.get
  let i = t.lines[line].table
  if i.isNone:
    return
  let sorts {.cursor.} = t.tables[i.get].at.sorts
  if sorts.isSome and sorts.get.columns.anyIt(it.column == column):
    return some((sorts.get.name, column))

func tableAt(t: Folded, k: int): tuple[section: Option[string], number: int] =
  ## Which table the line `k` is in, however the text is laid out.
  (t.sectionAt(k), t.tables[t.lines[k].table.get].number)

func sameRow(t: Folded, was: Folded, line: int): Option[int] =
  ## The first line in `t` of the row (or the headings) that the line `line` of `was` shows, the same text laid out
  ## another way (sorted, or folded): its key in the same table; none if it is not
  ## shown, or the line is in no table.
  if was.lines[line].table.isNone:
    return
  let (table, key) = (was.tableAt(line), was.keyOf(line))
  for k, l in t.lines:
    if l.table.isSome and l.first and t.keyOf(k) == key and t.tableAt(k) == table:
      return some(k)

func sameLine*(t: Folded, was: Folded, line: int): Option[int] =
  ## The line in `t` that the line `line` of `was` is, the same text laid out another way: its row (`sameRow`), or the
  ## same line of text; none if it is not shown.
  let said = was.lines[line].said
  if said.isNone:
    return t.sameRow(was, line)
  for k, l in t.lines:
    if l.said == said:
      return some(k)

func resorted(v: View, room: Room): View =
  ## The table under the cursor sorted by the column it is on: the better first, or if it is sorted so already, the
  ## other way round.  The text is laid out again, the window where it was, the cursor on the same row (its key in the
  ## same table: `laidout.keyOf`) or heading, the window following it.
  let (name, column) = v.sortingAt.get
  var choices = v.showing.choices
  let was = choices.sorted.getOrDefault(name, (column: -1, reversed: false))
  choices.sorted[name] =
    (column: column, reversed: was.column == column and not was.reversed)
  result = v
  result.showing = showingOf(v.showing.laid, choices, room)
  let line = result.showing.folded.sameRow(v.showing.folded, v.cursor.get.line)
  if line.isSome:
    result.cursor = some((line.get, column))
    result.goal = none(int)
    return result.followed(room)
  result = result.pushed(room)

func scrolled(v: View, m: Move, room: Room): View =
  ## The window moved by `m` (`moved`), the cursor pushed along.
  var w = v
  let t {.cursor.} = v.showing.folded
  w.at = moved(v.at, m, t, room, t.slideAt(v.cursor, t.inSight(v.at, room)))
  w.pushed(room)

func upDown(v: View, down: bool, room: Room): View =
  ## The cursor to the nearest line above or below with a place, on its place nearest to where the cursor wants to be
  ## (`wanted`, kept as its goal), the window following, if that line is in sight or one line from it; otherwise the
  ## window a line that way (lines with no place on them).
  let v = v.pushed(room)
  let scroll = (if down: mvLineDown else: mvLineUp)
  if v.cursor.isNone:
    return v.scrolled(scroll, room)
  let t {.cursor.} = v.showing.folded
  let places {.cursor.} = v.showing.places
  let line = v.cursor.get.line
  let under = t.firstUnder(v.at.top, room)
  var target = none(int)
  if down:
    for k in line + 1 ..< t.lines.len:
      if k >= under and places[k].len > 0:
        # (from a line that stays, the first in sight under it, not the next of the text)
        target = some(k)
        break
  else:
    for k in countdown(line - 1, 0):
      if places[k].len > 0:
        target = some(k)
        break
  let near =
    target.isSome and (
      target.get in t.inSight(v.at, room) or
      target.get in t.inSight(moved(v.at, scroll, t, room), room)
    )
  if not near:
    return v.scrolled(scroll, room)
  let want = v.wanted.get
  result = v
  result.cursor = some((target.get, places[target.get].nearest(want)))
  result.goal = some(want)
  result = result.followed(room, some(want))

func along(v: View, right: bool, room: Room): View =
  ## The cursor a place along its line, the window following.  A place that goes on past the window's edge that way (a
  ## ride's name wider than the window) scrolls the window through it first; at the end of the line the window scrolls
  ## on while the line does; with no place in sight, the window scrolls.
  let v = v.pushed(room)
  let scroll = (if right: mvRight else: mvLeft)
  if v.cursor.isNone:
    return v.scrolled(scroll, room)
  let (line, column) = v.cursor.get
  let places {.cursor.} = v.showing.places[line]
  let place = places[column]
  let keep = v.showing.folded.moving(line, room)
  let hidden =
    keep.isSome and (
      let seen = sight(keep.get, v.at.leftOf(v.showing.folded.slideOf(line)), room)
      if right:
        place.last - 1 > seen.b
      else:
        place.first >= keep.get and place.first < seen.a
    ) # (its end, or its start, past the edge)
  let next = column + (if right: 1 else: -1)
  if hidden or next notin 0 .. places.high:
    let scrolledOn = v.scrolled(scroll, room)
    if scrolledOn.at != v.at or next notin 0 .. places.high:
      return scrolledOn
  result = v
  result.cursor = some((line, next))
  result.goal = none(int)
  result = result.followed(
    room,
    some(
      if right:
        places[next].first
      else:
        places[next].last - 1
    ), # (in at its start going right, at its end going left)
  )

func headerward(v: View, next: bool, room: Room): View =
  ## The cursor to the next (or previous) section's header, the window following; at the last (first) it stays.
  result = v.pushed(room)
  let t {.cursor.} = v.showing.folded
  let headers = t.sections.mapIt(it.kept[0])
  if headers.len == 0:
    return
  let at =
    if result.cursor.isSome:
      result.cursor.get.line
    elif next:
      -1
    else:
      t.lines.len
  let found =
    if next:
      headers.filterIt(it > at)
    else:
      headers.filterIt(it < at)
  if found.len > 0:
    let header = (if next: found[0] else: found[^1])
    result.cursor = some((header, 0))
    result.goal = none(int)
    result = result.followed(room)

func more(s: Section, f: Fold): Fold =
  ## A step more of the section: folded, its selected rows (shown, with nothing to select), all (if it is selectable).
  case f
  of fdFolded:
    fdSelected
  of fdSelected, fdAll:
    (if s.selectable: fdAll else: fdSelected)

func less(s: Section, f: Fold): Fold =
  ## A step less of the section: all, its selected rows (shown, with nothing to select), folded.
  case f
  of fdAll: fdSelected
  of fdSelected, fdFolded: fdFolded

func rowOf(t: Folded, thing: Thing): Option[int] =
  ## The first line of the first row that shows `thing`, if one is shown.
  for k in 0 ..< t.lines.len:
    if t.thingOf(k) == some(thing):
      return some(k)

func openedUntil*(
    laid: LaidAs,
    folds: Choices,
    whole: Folded,
    line: int,
    room: Room,
    find: proc(t: Folded): Option[int] {.noSideEffect, raises: [].},
): Option[tuple[showing: Showing, line: int]] =
  ## The text with the section that the line `line` of `whole` (it all) is in shown a step more (`more`: folded, its
  ## selected, all) until `find` gives the line looked for, and that line.
  var choices = folds
  for step in Fold:
    let s = showingOf(laid, choices, room)
    let found = s.folded.find
    if found.isSome:
      return some((s, found.get))
    let owner = whole.lines[line].section
    if owner.isNone:
      return
    let section {.cursor.} = whole.sections[owner.get]
    choices.folds[section.name] = section.more(choices.foldOf(section))

func wholeOf*(laid: LaidAs, folds: Choices, room: Room): Showing =
  ## The text with every section showing all, its tables in the order they are in.
  showingOf(laid, Choices(all: true, sorted: folds.sorted), room)

func openedOn*(laid: LaidAs, folds: Choices, thing: Thing, room: Room): View =
  ## A text in the window with the cursor at the start of the row that shows `thing` (its first, in its first column:
  ## the row is what is looked for, the left what stays in sight), the window moved as little as it can to show it: the
  ## thing a summary was opened from.  If its section does not show that row, it is shown a step
  ## more (`more`: folded, its selected, all) until it does; with no row of it in the text, as `opened`.
  let whole = wholeOf(laid, folds, room).folded
  let row = whole.rowOf(thing)
  if row.isNone:
    return opened(laid, folds, room)
  let shown = openedUntil(
    laid,
    folds,
    whole,
    row.get,
    room,
    proc(t: Folded): Option[int] =
      t.rowOf(thing),
  )
  if shown.isNone:
    return opened(laid, folds, room)
  let (showing, line) = shown.get
  View(showing: showing, cursor: some((line, 0))).followed(room).pushed(room).pointed(
    room
  )

func refolded(v: View, m: Move, room: Room): View =
  ## The sections' states after a move about them: `Enter` on a header steps its section on (`more`, and from all back
  ## to folded; elsewhere it does nothing), `=` shows the section the cursor is in (on its header or under it) a step
  ## more and `-` a step less (with the cursor in none, nothing), `+` and `_` every section.  The text is laid
  ## out again; the cursor stays on its row, where it was in the window, if that is still shown (`sameRow`); otherwise a
  ## cursor in a section goes to its header, where it was in the window (if the section is staying at the
  ## top, those under it are where they were).
  let t {.cursor.} = v.showing.folded
  let owner = (if v.cursor.isSome: t.lines[v.cursor.get.line].section
  else: none(int))
  var folds = v.showing.choices
  case m
  of mvEnter:
    if owner.isNone or t.sections[owner.get].kept[0] != v.cursor.get.line or
        v.cursor.get.column != 0:
      return v # (not on a header's mark and name: the rest of its line is text)
    let s = t.sections[owner.get]
    let now = folds.foldOf(s)
    folds.folds[s.name] = (if s.more(now) == now: fdFolded
    else: s.more(now)) # (from the last state back to folded)
  of mvSectionLess, mvSectionMore:
    if owner.isNone:
      return v
    let s = t.sections[owner.get]
    let now = folds.foldOf(s)
    folds.folds[s.name] = (if m == mvSectionMore: s.more(now)
    else: s.less(now))
  of mvShowLess, mvShowMore:
    for s in t.sections:
      let now = folds.foldOf(s)
      folds.folds[s.name] = (if m == mvShowMore: s.more(now)
      else: s.less(now))
  else:
    raiseAssert "not a move about folds: " & $m
  result = v
  result.showing = showingOf(v.showing.laid, folds, room)
  let row =
    if v.cursor.isSome:
      result.showing.folded.sameRow(t, v.cursor.get.line)
    else:
      none(int)
  if row.isSome:
    result.at.top =
      max(0, row.get - max(0, t.inSight(v.at, room).find(v.cursor.get.line)))
    result.cursor = some((row.get, v.cursor.get.column))
    result = result.followed(room)
  elif owner.isSome:
    let name = t.sections[owner.get].name
    let header = result.showing.folded.sections.filterIt(it.name == name)[0].kept[0]
    let line = v.cursor.get.line
    result.at.top =
      if line < t.firstUnder(v.at.top, room) and t.hold.isSome and
          line in t.hold.get.lines and m notin {mvShowLess, mvShowMore}:
        # (staying above other sections: they stay where they are in the window)
        max(header, v.at.top + result.showing.folded.lines.len - t.lines.len)
      else:
        max(0, header - max(0, t.inSight(v.at, room).find(line)))
    result.cursor = some((header, 0))
    result.goal = none(int)
    result = result.followed(room)
  result = result.pushed(room)

func stepped*(v: View, m: Move, room: Room): View =
  ## The view after a move: the cursor moved (`↑ ↓ ← →`, `Tab`) with the window following it, the folds changed (`Enter`
  ## on a header, `-` `=` `_` `+`) with the cursor staying on its row, or the window moved (the other keys) with the
  ## cursor pushed along by its edge.  When the cursor comes to a row that is about another part of the text's picture,
  ## the picture is drawn and moved to show it (`pointed`).
  let after =
    case m
    of mvCellUp, mvCellDown:
      v.upDown(m == mvCellDown, room)
    of mvCellLeft, mvCellRight:
      v.along(m == mvCellRight, room)
    of mvHeaderNext, mvHeaderPrevious:
      v.headerward(m == mvHeaderNext, room)
    of mvEnter:
      if v.sortingAt.isSome:
        v.resorted(room)
      else:
        v.refolded(m, room)
    of mvSectionLess, mvSectionMore, mvShowLess, mvShowMore:
      v.refolded(m, room)
    of mvStay, mvLineUp, mvLineDown, mvPageUp, mvPageDown, mvPageOrNext, mvTop, mvEnd,
        mvLeft, mvRight, mvNext, mvPrevious, mvFirst, mvLast, mvKeys, mvWider, mvCloser,
        mvQuit, mvBack, mvSearch, mvMatchNext, mvMatchPrevious:
      v.scrolled(m, room)
  after.pointed(room)

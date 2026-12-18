## The window: a text larger than the terminal shown a window at a time, the keys moving it up and down and sideways
## (`pager`), what fits in the window staying still when it is scrolled sideways (a line of text that fits, a table all
## of whose lines do: a table moves as one), with a status line at the bottom: the thing's place among those paged
## through (the summary's `n` and `p`), the section at the top of the window, which rows are shown, of how many, arrows
## where there is more, the sections below the window, and the text's last line (`done: 40 of 1,121 activities`); `?`
## shows the keys in its place.  What stays put: the text's title at the top; a table's headings under it when they have
## gone off the top and the table's rows are still shown; and a table's first column at the left when the window is
## scrolled sideways (the start of an activity: which row it is).  A line cut at an edge is marked there (`‹`, `›`).  A
## table is laid out at its natural width (nothing wrapped: the window scrolls instead), its gaps between columns a
## spring between `tabular.minGap` (`plainMinGap` without colour) and `maxGap` spaces, fitted to the window (`tableOf`),
## and a line of text is widened to the window where it is narrower (`line.widened`: where it says; not as markup,
## `line.widens`).  A line is drawn once (`line.Drawn`, with its stand-ins), then cut and its edges marked.  Printed, a
## text is what the window would show were it as high as the text (to a terminal, as wide as it; with no terminal, as
## wide as the text: `boundless`, nothing wrapped nor widened), without its status line and marks (`whole`:
## `pager.showText`).  Pure: what a key does, where the window may be, and what a page holds; the drawing is `screen`'s.
##
## A cursor moves over the text as over a spreadsheet (`View`, `stepped`): its places are the cells of the tables (the
## headings' too; a row wrapped over lines has its cells on its first), the sections' headers, and a line of text wider
## than the window, whole (`placesOf`), and it is always on the screen.  The arrows move it: `←` `→` a cell along the
## row, the window first scrolling through a cell that goes on past its edge, and at the row's end on while the line
## does (`along`), `↑` `↓` to the nearest place that way, the window scrolling a line at a time over text with none; the
## window follows it.  The other keys scroll the window, and the cursor is pushed along by its edge.  Going up and down
## (and pushed to another line), the cursor keeps where it wants to be across the lines, as an editor's does
## (`View.goal`): on each line it is on the place nearest to that column, so that it goes back to the right in a table
## after a header or a narrower table took it left; any other move of the cursor makes where it is where it wants to
## be.  In colour the cursor's place is in `cursor`; without colour it is in
## brackets, in the columns kept for them (`tabular.plainLead`, `plainMinGap`); as markup it is `<cursor ...>` (a
## table's cells are between its `|`).  The cursor is drawn as a page is (`page`), on the line it is on, never kept in
## the text: the text as shown (`Showing`: folded, its places found) is made again only when the text is laid out
## again or its folds change, not as the cursor moves.
##
## A text in sections (the summary's) shows each in one of three states (`Fold`): folded, its headline only
## (`Section.kept`), its header marked `+`; its selected rows, marked `-` (only a section whose rows can be selected:
## `Section.selectable`); or all, marked `=` (the marks in `fold`: more shown as they go).  A section opens on its selected rows if it can (all, in the text of
## `--all`: `Choices.all`), otherwise all.
## `Tab` and `Shift-Tab` move the cursor from header to header; `Enter` on a header steps its section on (folded, the
## selected, all, folded), `=` shows the section the cursor is in a step more and `-` a step less, `+` and `_` every
## section; the text is laid out again (`LaidAs`: a section showing its
## selected has only those laid out) and the cursor goes to its section's header.  The states chosen are kept by the
## sections' names from one text to the next (`Choices`); the cursor starts at the first place in sight of each text.
##
## A table may say what its rows show (`Things`: climbs, named in its first column); the cell that names a thing is in
## `jump`, and Enter on it opens that thing among the selection of its kind if its section shows the selected (`-`),
## among all of them if it shows all (`=`): `opening`, which what shows the text acts on (`pager.browse`, the
## summary).  A table may also say which of its headings sort it (`TableSorts`), in `sort`: Enter on one, or on a cell under it (the cursor following its row), sorts the table
## by it, the better first, and again the worse (`Choices.sorted`, by the table's name, kept from text to text like the
## sections' states; the text is laid out again in that order: `LaidAs`), and a name opened from a table sorted by a
## key of its subject opens in that order (`Opening.sort`).  Esc and Backspace go back to the text before (`Around.path`, shown at the
## start of the status line), and quit at the first.

import std/[algorithm, options, sequtils, strutils, tables]
import ../../../core/[columns, keys, line, markup, tabular]
import ./units

{.push raises: [].}

type
  Thing* = object
    ## a thing of a subject, that the window can open (a climb): its subject's name and its id (internal: never shown)
    subject*: string
    id*: int64

  Things* = object
    ## what a table's rows show: things of one subject, each named in one column
    subject*: string ## the subject's name ("climbs")
    column*: int ## the column that names them, from 0
    ids*: seq[int64] ## each row's, in order

  SortColumn* = object ## a heading that sorts its table
    column*: int
    key*: Option[string]
      ## the key of the subject of the table's things that orders them the same way (`nch summary --sort`), which a
      ## jump from the table keeps; none: no key does (an effort's time)

  TableSorts* = object ## what a table's headings sort by
    name*: string
      ## the table's, among those of the text, for the order chosen (`Choices.sorted`): "efforts/climbs"
    columns*: seq[SortColumn]

  InTable* = object ## of a line in a table, what the window needs to know of it
    row*: int
      ## the row it shows, from 0 (-1: the headings, or the rule under them); a row wrapped over several lines gives
      ## each of them its number
    width*: int ## the table's width (its widest line), as a table moves sideways as one
    frozen*: int
      ## the columns at its left that stay when the window is scrolled sideways (the table's first column and the gap
      ## after it)
    heading*: Option[int]
      ## the line of the table's headings, in the text (that line itself for the headings); none: the table has none
    thing*: Option[Thing] ## the thing its row shows, if the table says (`Things`)
    naming*: int ## the column that names the thing
    sorts*: Option[TableSorts] ## what its headings sort by, if any do

  LaidLine* = object
    ## a line of a text laid out for the window, and what the window needs to know of it
    line*: Line
    table*: Option[InTable]
      ## the table it is in; none: a line of text, which moves whole

  Laid* = object ## a text laid out for the window
    title*: Option[Line] ## at the top of the window, whatever is shown under it
    lines*: seq[LaidLine]
    sections*: seq[Section] ## the text's sections, if it has them, in order

  LaidOut* = proc(room: Room): Laid {.closure, noSideEffect, raises: [].}
    ## a text laid out for a room (as wide as the window), again when the window is resized

  LaidAs* = proc(room: Room, folds: Choices): Laid {.closure, noSideEffect, raises: [].}
    ## a text laid out for a room, and as its sections' states say (a section showing its selected rows has only those
    ## laid out: `foldOf`), again when the window is resized or a state changes

  Section* = object ## a part of a text, with a name, that can be folded
    name*: string
    first*: int ## the line it begins at
    kept*: seq[int]
      ## the lines it shows folded: its headline, its header (the line marked) first; those before it are shown too
    selectable*: bool
      ## its rows can be selected: it can show the selected alone (`fdSelected`), and what it opens is then the
      ## selection (`opening`)

  Fold* = enum ## what a section shows
    fdFolded ## its headline (`Section.kept`), its header marked `+`
    fdSelected
      ## its selected rows (a table with none left out), marked `-`; only a selectable section
    fdAll ## every row, marked `=`

  Sorted* = tuple[column: int, reversed: bool]
    ## how a table is sorted: by the column (a heading that sorts), the better first or (`reversed`) the worse

  Choices* = object
    ## what the reader chose of a text, kept from one text to the next: the sections' states and the tables' orders,
    ## by their names
    folds*: Table[string, Fold]
    all*: bool
      ## a section not chosen shows all its rows (the text of `--all`); otherwise its selected, if it is selectable
    sorted*: Table[string, Sorted]
      ## by the name of the table (`TableSorts.name`); none: its own order

  Around* = object ## what the status line says beside where the window is
    path*: seq[string]
      ## the texts the window came through to this one (the subjects of the summaries opened: `activities › climbs`);
      ## none: this is the first, and Esc quits
    place*: Option[tuple[at, count: int]]
      ## the text's place (from 0) among those the window pages through (the summary's things)
    last*: Option[Line] ## the text's last line (`done: 40 of 1,121 activities`)

  Cursor* = tuple[line, column: int]
    ## where the cursor is, in the text as shown (folded): the line of a place (a header's, or a row's first) and which
    ## of its places, from the left (0 on a header)

  Place = object ## a place of the cursor on its line
    spans: Slice[int] ## its spans
    first, last: int ## its columns, as drawn: from `first` up to `last`

  Opening* = object ## what Enter on a thing's name opens
    thing*: Thing
    sort*: Option[tuple[key: string, reversed: bool]]
      ## the order of its table, if it is sorted by a key of the thing's subject (`SortColumn.key`)
    all*: bool
      ## among all the things of its kind (its section shows all); otherwise among the selection (it shows the selected)

  Showing* = object
    ## a text as the window shows it, made again only when the text or its folds change (`showingOf`): the cursor and
    ## the window's position are in its lines; the cursor is drawn on a page as it is drawn (`page`), never kept in it
    laid: LaidAs ## how it is laid out
    choices*: Choices
    folded*: Laid ## as shown, its sections folded as `choices` says
    places: seq[seq[Place]]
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
    top*: int ## the first line shown (under the headings that stay, if any)
    left*: int ## the first column shown (right of the column that stays)

  Move* = enum
    mvStay ## nothing moves (an unknown key; a resized window: the page is drawn again)
    mvLineUp ## the window a line (`k`); the cursor pushed along by its edge
    mvLineDown
    mvCellUp ## the cursor to the row above (`↑`), the window following it
    mvCellDown
    mvCellLeft ## the cursor a cell along the row (`←`)
    mvCellRight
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
    mvHeaderNext ## the cursor to the next section's header
    mvHeaderPrevious
    mvEnter
      ## what the cursor's place does: a header, its section's next state (`Fold`); a thing's name, open it
    mvBack ## back to the text before (Esc, Backspace); at the first, quit
    mvSectionLess ## the cursor's section a step less (`-`): all, the selected, folded
    mvSectionMore ## the cursor's section a step more (`=`): folded, the selected, all
    mvShowLess ## every section a step less (`_`)
    mvShowMore ## every section a step more (`+`)
    mvKeys ## the keys in place of the status line, until the next key
    mvQuit

const sideways* = 8
  ## the columns a key moves the window sideways (one at a time is too slow to be of use)

func keysLine*(paging, folding: bool, opening = false, back = false): Line =
  ## What `?` shows in place of the status line (`paging`: through texts, with `n` and `p`; `folding`: a text in
  ## sections; `opening`: with things to open, and tables to sort; `back`: a text opened from another).
  let pages =
    if paging:
      " · n p (Shift ← →), space at the end: the next, the previous · Shift Home End: the first, the last"
    else:
      ""
  let folds =
    if folding:
      " · Tab Shift-Tab: a section · Enter on it: the selected, all, fold · - =: its section a step less, more · _ +: every section"
    else:
      ""
  let opens =
    if opening:
      " · Enter on a name: open it, on a heading or under it: sort by it (again: the other way)"
    else:
      ""
  let quits = (if back: " · Esc ⌫: back · q: quit" else: " · q Esc: quit")
  ~"<hide ↑ ↓ ← →: the cursor · k j: a line · h l: sideways · space PgDn, PgUp b: a page · Home End (g G): the ends{pages}{folds}{opens}{quits}>"

func widenedTo(line: Line, room: Room): Line =
  ## The line as wide as the room where it says (`fill`), if it is narrower and the room has a width.
  let w = line.drawnWidth(room)
  if room.widens and w < room.columns:
    widened(@[line], room.columns - w)[0]
  else:
    line

func textOf*(lines: seq[Line], room: Room): Laid =
  ## Lines of text: in no table, moving whole, each widened to the room where it says.
  Laid(lines: lines.mapIt(LaidLine(line: it.widenedTo(room))))

func titled*(t: Laid, title: Line, room: Room): Laid =
  ## The text under a title (widened to the room where it says).
  result = t
  result.title = some(title.widenedTo(room))

func section*(t: Laid, name: string, kept: seq[int], selectable = false): Laid =
  ## The text as a section of its own, showing the lines `kept` when folded (one at least: its header first);
  ## `selectable`, its rows can be selected.
  doAssert kept.len > 0, "a section shows its header when folded"
  result = t
  result.sections = @[Section(name: name, first: 0, kept: kept, selectable: selectable)]

func foldOf*(f: Choices, name: string, selectable: bool): Fold =
  ## What the section `name` shows: as chosen, or if not chosen all (`Choices.all`) or the selected; the selected only
  ## if it is `selectable`, otherwise all.
  let chosen = f.folds.getOrDefault(name, (if f.all: fdAll else: fdSelected))
  if chosen == fdSelected and not selectable: fdAll else: chosen

func foldOf(f: Choices, s: Section): Fold =
  f.foldOf(s.name, s.selectable)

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

const cursorStyle = styleName"cursor"
const jumpStyle = styleName"jump"
const sortStyle = styleName"sort"
const foldStyle = styleName"fold"
const sortedStyle = styleName"sorted"
const cursorOpens = "<cursor"
  ## where the cursor starts, as markup (`withCursor`): `<cursor ...>`, or `<cursor>`

func cursorRoom(drawing: Drawing): int =
  ## The columns the cursor adds to a line (`withCursor`): without colour, its `]` after the last column (its `[` is in
  ## the columns kept before a row); as markup, `<cursor ` and `>`.
  case drawing
  of dwColour:
    0
  of dwPlain:
    1
  of dwMarkup:
    cursorOpens.len + 2 # (and its space and `>`)

func tableOf*(
    rows: seq[RuledLine], room: Room, things = none(Things), sorts = none(TableSorts)
): Laid =
  ## The lines of a table, each with the row it shows (`ruledRows`, laid out as it is printed, at its natural width:
  ## `unbounded`), its headings (row -1) staying above its rows, its first column at the left.  In a window, its gaps
  ## (`fill`) are made to fit the room, as a spring: between `minGap` (`plainMinGap` without colour) and `maxGap` spaces
  ## each, past which the window scrolls (too narrow) or the table grows no more (too wide); its width allows for the
  ## cursor (`cursorRoom`).  Printed, or as markup, it is as it is.  With `things`, each row's line knows the thing it
  ## shows (one for each row); with `sorts`, every line knows what the headings sort by.
  doAssert things.isNone or
    things.get.ids.len == rows.filterIt(it.row >= 0).mapIt(it.row).deduplicate.len,
    "a thing for each row of the table"
  func isGap(s: Span): bool =
    anyStyle(fillStyle) in s.styles

  let lines = rows.mapIt(it.line)
  let widest = lines.mapIt(it.drawnWidth(room)).foldl(max(a, b), 0)
  let gaps = (if lines.len > 0: lines[0].filterIt(it.isGap) else: @[])
  let fewest = (if room.drawing == dwPlain: plainMinGap else: minGap)
  let least = -gaps.mapIt(max(0, @[it].width - fewest)).foldl(a + b, 0)
    # (the most the gaps may lose: a lined table's, of one space, none)
  let most = gaps.len * (maxGap - printGap)
  let extra = (if room.widens: clamp(room.columns - widest, least, most)
  else: 0)
  let shown = (if extra != 0: widened(lines, extra) else: lines)
  let keep = (if shown.len > 0: firstGap(shown[0]) else: 0)
  let width =
    shown.mapIt(it.drawnWidth(room)).foldl(max(a, b), 0) + cursorRoom(room.drawing)
  let headings = rows.mapIt(it.row).find(-1)
  for k, line in shown:
    result.lines.add LaidLine(
      line: line,
      table: some(
        InTable(
          row: rows[k].row,
          width: width,
          frozen: keep,
          heading: (if headings >= 0: some(headings) else: none(int)),
          thing:
            if things.isSome and rows[k].row >= 0:
              some(Thing(subject: things.get.subject, id: things.get.ids[rows[k].row]))
            else:
              none(Thing),
          naming: (if things.isSome: things.get.column else: 0),
          sorts: sorts,
        )
      ),
    )

func heading(l: LaidLine): Option[int] =
  ## The line of the headings of the table the line is in, if it has them.
  if l.table.isSome:
    l.table.get.heading
  else:
    none(int)

func headedBy(l: LaidLine, heading: Option[int]): LaidLine =
  ## The line, in a table, its headings at another line (the text it is in changed); a line of text as it is.
  result = l
  if l.table.isSome:
    var t = l.table.get
    t.heading = heading
    result.table = some(t)

func whole*(t: Laid): seq[Line] =
  ## The text as it is printed: its title, then its lines (laid out in a `boundless` room: nothing wrapped or widened).
  (if t.title.isSome: @[t.title.get] else: @[]) & t.lines.mapIt(it.line)

func `&`*(a, b: Laid): Laid =
  ## One text after the other (the title the first's, if it has one).
  result = a
  if result.title.isNone:
    result.title = b.title
  for l in b.lines:
    let h = l.heading
    result.lines.add l.headedBy(
      if h.isSome:
        some(h.get + a.lines.len)
      else:
        h
    )
  for s in b.sections:
    result.sections.add Section(
      name: s.name,
      first: s.first + a.lines.len,
      kept: s.kept.mapIt(it + a.lines.len),
      selectable: s.selectable,
    )

func moveOf*(k: Key, paging = false): Move =
  ## What a key does (`paging`: through texts, where space goes on to the next once the end of one is shown).
  case k.kind
  of kkUp:
    mvCellUp
  of kkDown:
    mvCellDown
  of kkLeft:
    (if k.shift: mvPrevious else: mvCellLeft)
  of kkRight:
    (if k.shift: mvNext else: mvCellRight)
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
      mvHeaderNext
    of '\r', '\n':
      mvEnter
    of '-':
      mvSectionLess
    of '=':
      mvSectionMore
    of '_':
      mvShowLess
    of '+':
      mvShowMore
    of '?':
      mvKeys
    of 'q', 'Q', '\x03':
      mvQuit
    of '\e', '\x7f', '\b':
      mvBack
    else:
      mvStay
  of kkEnded:
    mvQuit
  of kkBackTab:
    mvHeaderPrevious
  of kkOther, kkInterrupted:
    mvStay

func rowsOf*(t: Laid, height: int): int =
  ## How many lines of the text a window `height` rows high shows (the last row is the status line, the first the title
  ## if there is one).
  max(1, height - 1 - (if t.title.isSome: 1 else: 0))

func held(t: Laid, top: int): bool =
  ## Whether, with the window's first line at `top`, a table's headings stay above it (gone off the top, the table
  ## still shown).
  top < t.lines.len and t.lines[top].heading.isSome and t.lines[top].heading.get < top

func lastTop(t: Laid, rows: int): int =
  ## The furthest the window's first line goes: the last line shown at the bottom (one line more when headings stay).
  result = max(0, t.lines.len - rows)
  if result > 0 and t.held(result):
    result = min(result + 1, t.lines.high)

func widest(t: Laid, room: Room): int =
  ## The width of the widest line, or table (with the columns it keeps for the cursor).
  t.lines
    .mapIt(
      max(it.line.drawnWidth(room), (if it.table.isSome: it.table.get.width else: 0))
    )
    .foldl(max(a, b), 0)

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
  of mvStay, mvNext, mvPrevious, mvFirst, mvLast, mvHeaderNext, mvHeaderPrevious,
      mvEnter, mvBack, mvSectionLess, mvSectionMore, mvShowLess, mvShowMore, mvKeys,
      mvQuit, mvCellUp, mvCellDown, mvCellLeft, mvCellRight:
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
    result.add t.lines[top].heading.get
  var k = top
  while result.len < rows and k < t.lines.len:
    result.add k
    inc k

func isHeader(t: Laid, k: int): bool =
  t.sections.anyIt(it.kept[0] == k)

func firstOfRow(t: Laid, k: int): bool =
  ## Whether the line `k` is the first of a row of a table (or its headings).
  let here = t.lines[k].table
  if here.isNone:
    return false
  if k == 0 or t.lines[k - 1].table.isNone:
    return true
  let before = t.lines[k - 1].table.get
  before.row != here.get.row or before.heading != here.get.heading

func styledOn(line: Line, spans: Slice[int], style: StyleName, trimmed: bool): Line =
  ## The line with its spans `spans` in `style` (the cursor, a name that opens), inside the styles round them all (a row's `tr`)
  ## and outside those within (`<cursor - <em efforts>>`); `trimmed`, the spaces at their ends left out (a cell's, not
  ## what it holds), and a cell that holds nothing an empty span in the style (`<cursor>`).
  var round = line[spans.a].styles
  for k in spans:
    var n = 0
    while n < min(round.len, line[k].styles.len) and round[n] == line[k].styles[n]:
      inc n
    round.setLen(n)
  for k, s in line:
    if k notin spans:
      result.add s
      continue
    let styles = round & style & s.styles[round.len ..^ 1]
    let lead =
      if trimmed and k == spans.a:
        s.text.len - s.text.strip(trailing = false).len
      else:
        0
    let trail =
      if trimmed and k == spans.b:
        s.text.len - s.text.strip(leading = false).len
      else:
        0
    let inner = s.text[lead ..< max(lead, s.text.len - trail)]
    if lead > 0:
      result.add Span(text: s.text[0 ..< lead], styles: s.styles)
    if inner.len > 0 or k == spans.b and not result.anyIt(style in it.styles):
      result.add Span(text: inner, styles: styles)
    if trail > 0 and lead + inner.len < s.text.len:
      result.add Span(text: s.text[lead + inner.len ..^ 1], styles: s.styles)

func placeOf(line: Line, spans: Slice[int], room: Room): Place =
  ## The place of the spans `spans`; as markup, its columns are those of `<cursor ...>` in the line drawn with it.
  if room.drawing != dwMarkup:
    return Place(
      spans: spans,
      first: line[0 ..< spans.a].drawnWidth(room),
      last: line[0 .. spans.b].drawnWidth(room),
    )
  let text = markupOf(line.styledOn(spans, cursorStyle, trimmed = true))
  let first = text.find(cursorOpens)
  doAssert first >= 0, "the cursor in a line as markup: " & text
  var (k, depth) = (first, 0)
  while true:
    case text[k]
    of '\\':
      inc k
    of '<':
      inc depth
    of '>':
      dec depth
    else:
      discard
    inc k
    if depth == 0:
      break
  Place(spans: spans, first: text[0 ..< first].columns, last: text[0 ..< k].columns)

func headerPlace(line: Line, room: Room): Place =
  ## A header's mark and name (`folded`: the mark, a space, then its name in `em`; the mark alone if it has none).
  var name = 0
  while name < line.len and styleName"em" notin line[name].styles:
    inc name
  if name == line.len:
    return line.placeOf(0 .. 0, room)
  var ends = name
  while ends < line.len and styleName"em" in line[ends].styles:
    inc ends
  line.placeOf(max(0, name - 2) ..< ends, room)

func cellPlaces(line: Line, room: Room): seq[Place] =
  ## The cells of a table's line.  Laid out, they are between its gaps (`fill`), the first after the columns a row keeps
  ## before it (`tabular.rowIndent`); as markup, between the ends of its cells (`|`), its styles round them.
  let gap =
    if room.drawing == dwMarkup:
      proc(s: Span): bool =
        s.styles.len > 0 and $s.styles[^1] == cellEnd
    else:
      proc(s: Span): bool =
        anyStyle(fillStyle) in s.styles
  let lead =
    if room.drawing == dwMarkup:
      0
    else:
      rowIndent(room.drawing).drawnWidth(room)
  var start = 0
  while start < line.len and (
    line[0 ..< start].drawnWidth(room) < lead or
    room.drawing == dwMarkup and line[start].styles.len == 0
  )
  :
    inc start
  var a = start
  for i in start ..< line.len:
    if gap(line[i]):
      if i > a:
        result.add line.placeOf(a ..< i, room)
      a = i + 1
  if a < line.len:
    result.add line.placeOf(a ..< line.len, room)

func wholePlace(line: Line, room: Room): seq[Place] =
  ## A line of text wider than the window, as one place (from its first span that is not blank), so that the cursor
  ## can reach it and scroll through it (`along`); none if it fits, or holds nothing.
  if line.drawnWidth(room) <= room.columns:
    return
  var first = 0
  while first < line.len and line[first].text.strip.len == 0:
    inc first
  if first < line.len:
    result.add line.placeOf(first .. line.high, room)

func placesOf(t: Laid, room: Room): seq[seq[Place]] =
  ## Of each line of the text, the places of the cursor on it, from the left: a header's, the cells of the first line
  ## of a row, or a line of text wider than the window, whole.
  for k, l in t.lines:
    result.add(
      if t.isHeader(k):
        @[headerPlace(l.line, room)]
      elif t.firstOfRow(k):
        cellPlaces(l.line, room)
      elif l.table.isNone:
        wholePlace(l.line, room)
      else:
        @[]
    )

func withCursor(line: Line, place: Place, drawing: Drawing): Drawn =
  ## The line drawn with the cursor on the place: in colour, its columns in `cursor`; as markup, what it holds in
  ## `<cursor ...>`; without colour, between brackets, in the columns kept for them before and after
  ## (`tabular.plainLead`, `plainMinGap`).
  case drawing
  of dwColour:
    line.styledOn(place.spans, cursorStyle, trimmed = false).asDrawn(drawing)
  of dwMarkup:
    line.styledOn(place.spans, cursorStyle, trimmed = true).asDrawn(drawing)
  of dwPlain:
    let d = line.asDrawn(drawing)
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

func cut(t: Laid, k, left: int, room: Room, cursor = none(Place)): Drawn =
  ## The line `k` as the window shows it, `left` columns along: its columns that stay, then those in sight; marked where
  ## it goes on past an edge, and where the cursor is, if it is on it.
  let line = t.lines[k].line
  let l =
    if cursor.isSome:
      line.withCursor(cursor.get, room.drawing)
    else:
      line.asDrawn(room.drawing)
  let n = l.width
  let table = t.lines[k].table
  if (if table.isSome: table.get.width else: n) <= room.columns:
    # (it fits: it stays, whatever the others do)
    return l
  let frozen = (if table.isSome: table.get.frozen else: 0)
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

func isHeadings(t: Laid, k: int): bool =
  t.lines[k].heading == some(k)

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

func ownerOf(t: Laid, k: int): Option[int] =
  ## The section the line `k` is in, by its place in `t.sections`.
  for i, s in t.sections:
    if s.first <= k:
      result = some(i)

func shownAt(t: Laid, f: Choices): seq[Option[int]] =
  ## Of each line of the text, its place in the text as shown with the folds (none: folded away).
  var n = 0
  for k in 0 ..< t.lines.len:
    let owner = t.ownerOf(k)
    if owner.isSome:
      let s = t.sections[owner.get]
      if f.foldOf(s) == fdFolded and k > s.kept[0] and k notin s.kept:
        result.add none(int)
        continue
    result.add some(n)
    inc n

const foldMarks: array[Fold, string] = ["+", "-", "="]
  ## a section's header's mark: folded `+` (Enter shows more), its selected `-` (more of it shown), all `=` (the most);
  ## `=` and `-` are the keys that show the cursor's section a step more or less (`+` and `_` every section)

func withMark(line: Line, fold: Fold, drawing: Drawing): Line =
  ## A section's header, marked as it shows (`foldMarks`, in `fold`) before its name (its first span in `em`, after its
  ## indent; at the start if it has none).  Without colour a space follows the name, for the cursor's `]` (`withCursor`).
  var name = 0
  while name < line.len and styleName"em" notin line[name].styles:
    inc name
  if name == line.len:
    name = 0
  var ends = name
  while ends < line.len and styleName"em" in line[ends].styles:
    inc ends
  let room = (if drawing == dwPlain and ends > name: @[span(" ")]
  else: @[])
  line[0 ..< name] & @[Span(text: foldMarks[fold], styles: @[foldStyle]), span(" ")] &
    line[name ..< ends] & room & line[ends ..^ 1]

func folded*(t: Laid, f: Choices, drawing: Drawing): Laid =
  ## The text as the window shows it: the folded sections their headlines only, each header marked as it shows
  ## (`foldMarks`).
  let at = t.shownAt(f)
  result.title = t.title
  for k, l in t.lines:
    if at[k].isNone:
      continue
    var laid = l
    for s in t.sections:
      if s.kept[0] == k:
        laid.line = l.line.withMark(f.foldOf(s), drawing)
    let h = l.heading
    result.lines.add laid.headedBy(
      if h.isSome:
        at[h.get]
      else:
        h
    ) # (the headings folded away with their table: none)
  for s in t.sections:
    result.sections.add Section(
      name: s.name,
      first: at[s.first].get,
      kept: s.kept.filterIt(at[it].isSome).mapIt(at[it].get),
      selectable: s.selectable,
    )

func tableRuns(t: Laid): seq[Slice[int]] =
  ## The lines of each table, side by side (a table's lines share its headings and its width: two tables may touch).
  func same(a, b: Option[InTable]): bool =
    a.isSome and b.isSome and a.get.heading == b.get.heading and
      a.get.width == b.get.width

  var k = 0
  while k < t.lines.len:
    if t.lines[k].table.isNone:
      inc k
      continue
    var j = k
    while j + 1 < t.lines.len and same(t.lines[j].table, t.lines[j + 1].table):
      inc j
    result.add k .. j
    k = j + 1

func targets(t: Laid, room: Room, choices: Choices): Laid =
  ## The text with the cells Enter acts on marked: each that names a thing in `jump` (the first line of its row), each
  ## heading that sorts in `sort`, and the one its table is sorted by in `sorted` too (`<sort <sorted gain>>`); each
  ## table as wide as it then is (as markup, `<jump ...>` adds columns).  In colour
  ## the whole cell is marked, padding too, as the cursor is (`withCursor`); as markup, what it holds.
  let trimmed = room.drawing != dwColour
  result = t
  for k, l in t.lines:
    if l.table.isNone:
      continue
    let cells = cellPlaces(l.line, room)
    if l.table.get.thing.isSome and t.firstOfRow(k):
      if l.table.get.naming < cells.len:
        result.lines[k].line =
          l.line.styledOn(cells[l.table.get.naming].spans, jumpStyle, trimmed)
    elif l.table.get.sorts.isSome and l.table.get.heading == some(k):
      let name = l.table.get.sorts.get.name
      let by =
        (if name in choices.sorted: choices.sorted.getOrDefault(name).column
        else: -1)
      for c in l.table.get.sorts.get.columns.mapIt(it.column).sorted(Descending):
        # (from the right: the spans to the left of a cell styled stay where they were)
        if c < cells.len:
          var line = result.lines[k].line
          if c == by:
            line = line.styledOn(cells[c].spans, sortedStyle, trimmed)
          result.lines[k].line = line.styledOn(cells[c].spans, sortStyle, trimmed)
  for run in result.tableRuns:
    let width =
      run.mapIt(result.lines[it].line.drawnWidth(room)).foldl(max(a, b), 0) +
      cursorRoom(room.drawing)
    for k in run:
      result.lines[k].table.get.width = max(result.lines[k].table.get.width, width)

func showingOf(laid: LaidAs, folds: Choices, room: Room): Showing =
  ## The text as the window shows it, laid out for the room and the folds, the names of things in `jump`, and the
  ## places of the cursor on it.
  let folded = laid(room, folds).folded(folds, room.drawing).targets(room, folds)
  Showing(laid: laid, choices: folds, folded: folded, places: folded.placesOf(room))

func page*(
    s: Showing,
    p: Position,
    around: Around,
    room: Room,
    height: int,
    keys: bool,
    cursor = none(Cursor),
): seq[Drawn] =
  ## The page of a window `height` rows high and `room` wide at `p`: the title, the lines (what stays, then what is in
  ## sight, the cursor on its place), blank rows after the end of the text, and the status line (or, with `keys`, the
  ## keys).
  let t = s.folded
  if t.title.isSome:
    result.add t.title.get.asDrawn(room.drawing).sliced(0, room.columns)
  let shown = t.shownLines(p.top, t.rowsOf(height))
  for k in shown:
    let place =
      if cursor.isSome and cursor.get.line == k:
        some(s.places[k][cursor.get.column])
      else:
        none(Place)
    result.add t.cut(k, p.left, room, place)
  while result.len < max(1, height - 1):
    result.add Drawn(newSeq[Span]())
  result.add (
    if keys:
      keysLine(
        around.place.isSome,
        t.sections.len > 0,
        t.lines.anyIt(it.table.isSome and it.table.get.thing.isSome),
        around.path.len > 0,
      )
    else:
      t.statusLine(p, shown, around, room)
  )
    .asDrawn(room.drawing)
    .truncated(room.columns)

func inSight(t: Laid, p: Position, height: int): seq[int] =
  t.shownLines(p.top, t.rowsOf(height))

func moving(t: Laid, k: int, room: Room): Option[int] =
  ## If the line `k` moves when the window is scrolled sideways (it does not fit), the columns at its left that stay.
  let table = t.lines[k].table
  let n =
    max(t.lines[k].line.drawnWidth(room), (if table.isSome: table.get.width else: 0))
  if n <= room.columns:
    return none(int)
  let frozen = (if table.isSome: table.get.frozen else: 0)
  some(if frozen < room.columns: frozen else: 0)

func whollyShown(t: Laid, k: int, place: Place, left: int, room: Room): bool =
  ## Whether the place on the line `k` is in sight whole, its brackets and the window's marks at the edges (`‹`, `›`)
  ## beside it, with the window `left` columns along.
  let keep = t.moving(k, room)
  if keep.isNone or place.last <= keep.get:
    return true
  let start = (if left > 0: keep.get + left + 1 else: 0)
    # (scrolled, the columns after those that stay, and the edge's mark; not scrolled, all of them)
  place.first - 1 >= start and place.last + 2 <= left + room.columns

func partlyShown(t: Laid, k: int, place: Place, left: int, room: Room): bool =
  ## Whether some of the place on the line `k` is in sight, with the window `left` columns along.
  let keep = t.moving(k, room)
  if keep.isNone or place.last <= keep.get:
    return true
  place.first < left + room.columns - 1 and place.last > keep.get + left + 1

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
  let places = v.showing.places
  if line < places.len and column < places[line].len:
    some(places[line][column].first)
  else:
    none(int)

func followed(v: View, room: Room, height: int): View =
  ## The view moved, as little as it can, to show the cursor: its line, then its place on it.
  result = v
  if v.cursor.isNone:
    return
  let t = v.showing.folded
  let (line, column) = v.cursor.get
  if line notin t.inSight(result.at, height):
    if line < result.at.top:
      result.at.top = line
    else:
      while line notin t.inSight(result.at, height):
        let next = moved(result.at, mvLineDown, t, room, height)
        if next == result.at:
          break
        result.at = next
  let place = v.showing.places[line][column]
  let keep = t.moving(line, room)
  if keep.isSome and not t.whollyShown(line, place, result.at.left, room):
    let space = room.columns - keep.get
    if place.first - 2 < keep.get + result.at.left or
        place.last - place.first + 4 > space:
      # (to its left, or wider than the window: its start at the left)
      result.at.left = max(0, place.first - 2 - keep.get)
    else:
      result.at.left = place.last + 2 - room.columns
  result.at = moved(result.at, mvStay, t, room, height)

func pushed(v: View, room: Room, height: int): View =
  ## The view with the window where it may be (`moved`) and the cursor in sight: pushed by the window's edge to the
  ## nearest place still in sight (a row, not the headings held above), in the same column if some of it is in sight
  ## (or the nearest in sight on its line); the first place in sight if it had none, or if the text changed under it;
  ## none if no place is in sight.
  result = v
  let t = v.showing.folded
  let places = v.showing.places
  result.at = moved(v.at, mvStay, t, room, height)
  let on = (if v.cursor.isSome: v.cursor.get.line else: -1)
  let lines = t.inSight(result.at, height).filterIt(
      places[it].len > 0 and (it >= result.at.top or it == on)
    )
    # (headings held above the rows only if the cursor is on them: pushed, it goes to the first row)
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
    elif v.cursor.get.line < result.at.top:
      lines[0]
    else:
      lines[^1]
  let here = places[line]
  let moved = valid and line != v.cursor.get.line
  let want = v.wanted
  var column =
    if not valid:
      0
    elif moved and want.isSome:
      here.nearest(want.get)
    else:
      min(v.cursor.get.column, here.high)
  if not t.partlyShown(line, here[column], result.at.left, room):
    let seen = toSeq(0 .. here.high).filterIt(
        t.partlyShown(line, here[it], result.at.left, room)
      )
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

func opened*(laid: LaidAs, folds: Choices, room: Room, height: int): View =
  ## A text in the window: at its top, its sections as `folds` says, the cursor at the first place in sight.
  View(showing: showingOf(laid, folds, room)).pushed(room, height)

func resized*(v: View, room: Room, height: int): View =
  ## The view on its text laid out again for a window resized: the window and the cursor where they were if they can
  ## be.
  var w = v
  w.showing = showingOf(v.showing.laid, v.showing.choices, room)
  w.pushed(room, height)

func opening*(v: View): Option[Opening] =
  ## What Enter opens where the cursor is: on a cell naming a thing, that thing, among all of its kind if its section
  ## shows all (or it is in none), otherwise among the selection; none elsewhere.
  if v.cursor.isNone:
    return
  let t = v.showing.folded
  let (line, column) = v.cursor.get
  let table = t.lines[line].table
  if table.isNone or table.get.thing.isNone or table.get.naming != column:
    return
  let owner = t.ownerOf(line)
  result = some(
    Opening(
      thing: table.get.thing.get,
      all: owner.isNone or v.showing.choices.foldOf(t.sections[owner.get]) == fdAll,
    )
  )
  let sorts = table.get.sorts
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
  let t = v.showing.folded
  let (line, column) = v.cursor.get
  let table = t.lines[line].table
  if table.isSome and table.get.sorts.isSome and
      table.get.sorts.get.columns.anyIt(it.column == column):
    return some((table.get.sorts.get.name, column))

func texts(l: LaidLine): string =
  l.line.mapIt(it.text).join

func resorted(v: View, room: Room, height: int): View =
  ## The table under the cursor sorted by the column it is on: the better first, or if it is sorted so already, the
  ## other way round.  The text is laid out again, the window where it was, the cursor on the same row (found by its
  ## text in the same table: the rows' order is the layout's) or heading, the window following it.
  let (name, column) = v.sortingAt.get
  var choices = v.showing.choices
  let was = choices.sorted.getOrDefault(name, (column: -1, reversed: false))
  choices.sorted[name] =
    (column: column, reversed: was.column == column and not was.reversed)
  let old = v.showing.folded.lines[v.cursor.get.line]
  result = v
  result.showing = showingOf(v.showing.laid, choices, room)
  let lines = result.showing.folded.lines
  for k, l in lines:
    if l.table.isSome and l.table.get.sorts.isSome and l.table.get.sorts.get.name == name and
        l.table.get.row >= 0 == (old.table.get.row >= 0) and l.texts == old.texts:
      result.cursor = some((k, column))
      result.goal = none(int)
      return result.followed(room, height)
  result = result.pushed(room, height)

func scrolled(v: View, m: Move, room: Room, height: int): View =
  ## The window moved by `m` (`moved`), the cursor pushed along.
  var w = v
  w.at = moved(v.at, m, v.showing.folded, room, height)
  w.pushed(room, height)

func upDown(v: View, down: bool, room: Room, height: int): View =
  ## The cursor to the nearest line above or below with a place, on its place nearest to where the cursor wants to be
  ## (`wanted`, kept as its goal), the window following, if that line is in sight or one line from it; otherwise the
  ## window a line that way (text with no place in it).
  let v = v.pushed(room, height)
  let scroll = (if down: mvLineDown else: mvLineUp)
  if v.cursor.isNone:
    return v.scrolled(scroll, room, height)
  let t = v.showing.folded
  let places = v.showing.places
  let line = v.cursor.get.line
  var target = none(int)
  if down:
    for k in line + 1 ..< t.lines.len:
      if k >= v.at.top and places[k].len > 0:
        # (from headings held above the rows, the first row shown, not the first of the table)
        target = some(k)
        break
  else:
    for k in countdown(line - 1, 0):
      if places[k].len > 0:
        target = some(k)
        break
  let sight = t.inSight(v.at, height)
  let near =
    target.isSome and (
      target.get in sight or (
        if down:
          target.get <= sight[^1] + 1
        else:
          target.get >= v.at.top - 1
      )
    )
  if not near:
    return v.scrolled(scroll, room, height)
  let want = v.wanted.get
  result = v
  result.cursor = some((target.get, places[target.get].nearest(want)))
  result.goal = some(want)
  result = result.followed(room, height)

func along(v: View, right: bool, room: Room, height: int): View =
  ## The cursor a place along its line, the window following.  A place that goes on past the window's edge that way (a
  ## ride's name wider than the window) scrolls the window through it first; at the end of the line the window scrolls
  ## on while the line does; with no place in sight, the window scrolls.
  let v = v.pushed(room, height)
  let scroll = (if right: mvRight else: mvLeft)
  if v.cursor.isNone:
    return v.scrolled(scroll, room, height)
  let (line, column) = v.cursor.get
  let place = v.showing.places[line][column]
  let keep = v.showing.folded.moving(line, room)
  let hidden =
    keep.isSome and (
      if right:
        place.last > v.at.left + room.columns - 1
      else:
        place.first >= keep.get and place.first < keep.get + v.at.left + 1
    )
    # (its end, or its start, past the edge: the edge's mark, `‹` `›`, covers a column)
  let next = column + (if right: 1 else: -1)
  if hidden or next notin 0 .. v.showing.places[line].high:
    let scrolledOn = v.scrolled(scroll, room, height)
    if scrolledOn.at != v.at or next notin 0 .. v.showing.places[line].high:
      return scrolledOn
  result = v
  result.cursor = some((line, next))
  result.goal = none(int)
  result = result.followed(room, height)

func headerward(v: View, next: bool, room: Room, height: int): View =
  ## The cursor to the next (or previous) section's header, the window following; at the last (first) it stays.
  result = v.pushed(room, height)
  let t = v.showing.folded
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
    result = result.followed(room, height)

func more(s: Section, f: Fold): Fold =
  ## A step more of the section: folded, its selected rows (if it is selectable), all.
  case f
  of fdFolded:
    (if s.selectable: fdSelected else: fdAll)
  of fdSelected, fdAll:
    fdAll

func less(s: Section, f: Fold): Fold =
  ## A step less of the section: all, its selected rows (if it is selectable), folded.
  case f
  of fdAll:
    (if s.selectable: fdSelected else: fdFolded)
  of fdSelected, fdFolded:
    fdFolded

func refolded(v: View, m: Move, room: Room, height: int): View =
  ## The sections' states after a move about them: `Enter` on a header steps its section on (`more`, and from all back
  ## to folded; elsewhere it does nothing), `=` shows the section the cursor is in (on its header or under it) a step
  ## more and `-` a step less (with the cursor in none, nothing), `+` and `_` every section.  The text is laid
  ## out again; a cursor in a section goes to its header, where it was in the window.
  let t = v.showing.folded
  let owner = (if v.cursor.isSome: t.ownerOf(v.cursor.get.line)
  else: none(int))
  var folds = v.showing.choices
  case m
  of mvEnter:
    if owner.isNone or t.sections[owner.get].kept[0] != v.cursor.get.line:
      return v
    let s = t.sections[owner.get]
    let now = folds.foldOf(s)
    folds.folds[s.name] = (if now == fdAll: fdFolded else: s.more(now))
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
  if owner.isSome:
    let name = t.sections[owner.get].name
    let header = result.showing.folded.sections.filterIt(it.name == name)[0].kept[0]
    result.at.top = max(0, header - (v.cursor.get.line - v.at.top))
    result.cursor = some((header, 0))
    result.goal = none(int)
  result = result.pushed(room, height)

func stepped*(v: View, m: Move, room: Room, height: int): View =
  ## The view after a move: the cursor moved (`↑ ↓ ← →`, `Tab`) with the window following it, the folds changed (`Enter`
  ## on a header, `-` `=` `_` `+`) with the cursor staying on its row, or the window moved (the other keys) with the cursor
  ## pushed along by its edge.
  case m
  of mvCellUp, mvCellDown:
    v.upDown(m == mvCellDown, room, height)
  of mvCellLeft, mvCellRight:
    v.along(m == mvCellRight, room, height)
  of mvHeaderNext, mvHeaderPrevious:
    v.headerward(m == mvHeaderNext, room, height)
  of mvEnter:
    if v.sortingAt.isSome:
      v.resorted(room, height)
    else:
      v.refolded(m, room, height)
  of mvSectionLess, mvSectionMore, mvShowLess, mvShowMore:
    v.refolded(m, room, height)
  of mvStay, mvLineUp, mvLineDown, mvPageUp, mvPageDown, mvPageOrNext, mvTop, mvEnd,
      mvLeft, mvRight, mvNext, mvPrevious, mvFirst, mvLast, mvKeys, mvQuit, mvBack:
    v.scrolled(m, room, height)

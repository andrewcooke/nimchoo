## A text laid out for the window (`window`), as deep as the document is: its title, then its parts, each a section (a
## name, the lines it shows folded, whether its rows can be selected) or text outside any, of blocks, each lines of
## text, a picture (`Picture`: the profile of a ride, which shows what the cursor's row is about) or a table (one
## record: its lines, each with the row it shows, where its columns are, the things its rows show and what its headings
## sort by).  Made by `textOf`, `pictureOf`, `tableOf`, `section`, `titled` and `&`, which put parts side by side and
## never number one part's lines from another's.  What the window moves over is the text as shown (`Folded`: its
## sections folded as chosen, each header marked, its lines one after another), made from the tree when it is shown, and
## the places of the cursor on each of its lines (`placesOf`).  Pure.

import std/[algorithm, options, sequtils, strutils, tables]
import ../../../core/[line, tabular]
import ./about

export about

{.push raises: [].}

type
  Thing* = object
    ## a thing of a subject, that the window can open (a climb): its subject's name and its id (internal: never shown)
    subject*: string
    id*: int64

  Behind* = Option[seq[int64]]
    ## the things shown behind that of a picture (the rides behind a climb on its map), by their ids, in order: those
    ## the text lists, as its reader chose to see them (`listed`); none: whatever there is

  Jump* = object ## what Enter on a place opens: a thing, among others
    thing*: Thing
    all*: bool ## among all the things of its kind; otherwise among the selection

  HeadItem* = object ## a part of what follows a headline's title, a place of the cursor
    spans*: Slice[int]
    jump*: Option[Jump] ## what Enter on it opens (in `jump`); none: nothing

  Headed* = object
    ## a line a section shows folded, as a headline: where its title and its items are
    title*: Slice[int] ## the spans of its title, `NAME:` (none: it is not a headline)
    items*: seq[HeadItem]
      ## the places of the cursor after the title, in order; none: the rest of the line is one

  Things* = object
    ## what a table's rows show: things of one subject (each row's `tabular.Row.id`), each named in one column
    subject*: string ## the subject's name ("climbs")
    column*: int ## the column that names them, from 0
    all*: bool
      ## each opens among all of its kind, and the section does not tell the selected from the others (as `Jump.all`)

  Pictured* = object ## a picture, drawn
    lines*: seq[Line]
    marked*: bool ## what the cursor's row is about is shown on it
    inSight*: Option[Slice[int]]
      ## the columns to have in sight, where that is in one place (a stretch of a ride; a band is all over it)
    overview*: Option[Overview]
      ## its first line is an overview of the whole (a sparkline), which stays as the rest moves sideways and is a place
      ## of the cursor, from which `←` and `→` move the rest; none: every line is of the picture, and none a place

  Overview* = proc(seen: Slice[int]): Line {.closure, noSideEffect, raises: [].}
    ## the overview of a picture when the columns `seen` of it are in the window, saying which part they are; as wide
    ## whatever they are

  Picture* = proc(chosen: Option[About]): Pictured {.closure, noSideEffect, raises: [].}
    ## a drawing of a thing from end to end (a ride's profile), on which what the cursor's row is about is shown
    ## (`about`), made for the width of the room it is laid out for; as many lines whatever it is, so that what is under
    ## it does not move as the cursor does

  SortColumn* = object ## a heading that sorts its table
    column*: int
    key*: Option[string]
      ## the key of the subject of the table's things that orders them the same way (as `--sort` of its command), which
      ## a jump from the table keeps; none: no key does (an effort's time)

  TableSorts* = object ## what a table's headings sort by
    name*: string
      ## the table's, among those of the text, for the order chosen (`Choices.sorted`): "efforts/climbs"
    columns*: seq[SortColumn]

  Fold* = enum ## what a section shows
    fdFolded ## its headline (its lines kept), its header marked `+`
    fdSelected
      ## its selected rows (a table with none left out), marked `-`; a section with nothing to select (not
      ## `selectable`), all of it: shown, its two states `+` and `-`
    fdAll ## every row, marked `=`; only a selectable section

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

  TableAt* = object
    ## a table laid out for the window: what is known of it, whatever its lines
    columns*: seq[ColumnAt]
      ## where its columns are, as laid out (`tabular.Ruled`): the cells of its rows, the places of the cursor
    width*: int
      ## its width (its widest line, and the cursor's room), as a table moves sideways as one
    frozen*: int
      ## the columns at its left that stay when the window is scrolled sideways (its first column and the gap after it)
    things*: Option[Things] ## what its rows show, if it says
    ids: seq[int64] ## each row's thing's id, if it shows things
    keys: seq[int]
      ## each row's place in the table's own order: what the row is, wherever it is sorted to (`rowAt`)
    about: seq[Option[About]]
      ## what each row is about on the text's picture, by its place in the table's own order (`keys`); empty: nothing
    sorts*: Option[TableSorts] ## what its headings sort by, if any do
    number: Option[int]
      ## which of its section's tables it is, whichever are laid out; none: all of the text's always are

  BlockKind = enum
    lkText ## lines of text, each moving whole
    lkPicture ## a drawing, moving as one
    lkTable ## a table

  Block = object
    case kind: BlockKind
    of lkText:
      text: seq[Line]
      still: bool ## its lines hold no place of the cursor (a title)
    of lkPicture:
      picture: Picture
      plain: Pictured ## as it is with nothing chosen
    of lkTable:
      rows: seq[RuledLine] ## its lines, each with the row it shows
      table: TableAt

  Head = object ## of a part that is a section, what the window knows of it
    name: string
    kept: seq[int]
      ## the lines it shows folded, from the part's first: its headline, its header first; those before it are shown too
    heads: seq[Headed]
      ## of each of the lines `kept`, where its title and items are, if it is a headline: places of the cursor apart
      ## from the rest of its line; the header's mark goes before its title (none: at the header's start)
    selectable: bool
    points: bool ## its rows are about parts of the text's picture
    lists: seq[string] ## the subjects of the things its tables show

  Part = object ## a section of a text, or text outside any
    head: Option[Head]
    blocks: seq[Block]

  Laid* = object ## a text laid out for the window
    parts: seq[Part]

  LaidOut* = proc(room: Room): Laid {.closure, noSideEffect, raises: [].}
    ## a text laid out for a room (as wide as the window), again when the window is resized

  LaidAs* = proc(room: Room, folds: Choices): Laid {.closure, noSideEffect, raises: [].}
    ## a text laid out for a room, and as its sections' states say (a section showing its selected rows has only those
    ## laid out: `foldOf`), again when the window is resized or a state changes

  ShownLine* = object ## a line of the text as shown
    line*: Line
    table*: Option[int]
      ## the table it is in (`Folded.tables`); none: a line of text, which moves whole
    row*: int
      ## the row of its table it shows, from 0 (-1: the headings, or the rule under them); a row wrapped over several
      ## lines gives each of them its number
    first*: bool ## the first line of its row (or of its headings)
    section*: Option[int] ## the section it is in (`Folded.sections`)
    still*: bool ## it holds no place of the cursor (a title, a drawing)
    stays: int
      ## of a line of text, the columns at its left that stay when the window is scrolled sideways: a headline's title
      ## and the space after it
    said*: Option[int]
      ## which of the text's lines of text (or overviews of a picture) it is, those folded away counted too, so that it
      ## is known however the text is folded; none: blank, or of a table or a drawing
    picture*: Option[tuple[at, line: int]]
      ## the picture it is of (`Folded.pictures`), and which of its lines
    inSight*: Option[Slice[int]] ## the columns of its picture to have in sight

  ShownTable* = object ## a table as shown
    at*: TableAt
    number*: int
      ## which table it is of its section (or if it does not say, of the text), however the text is laid out
    heading*: Option[int]
      ## the line of its headings, in the text as shown; none: it has none (or they are folded away)

  Section* = object ## a section as shown
    name*: string
    first*: int ## its first line
    kept*: seq[int] ## its lines shown folded, its header first
    heads: seq[Headed]
      ## of each of its lines `kept`, where its title and items are (none: it is not a headline), the header's after
      ## its mark
    selectable*: bool
      ## its rows can be selected: it can show the selected alone (`fdSelected`), and what it opens is then the
      ## selection (`window.opening`)
    lists: seq[string] ## the subjects of the things its tables show, folded or not

  Hold* = object
    ## a section that stays at the top of the window while the sections after it that point into its picture are in
    ## sight (`Folded.hold`)
    lines*: Slice[int] ## its lines, from its header
    last*: int ## the last line of the sections it stays over

  ShownPicture = object ## a picture as shown
    picture: Picture
    drawn: Pictured

  Folded* = object
    ## a text as the window shows it in a room: its sections folded as chosen, its lines one after another, each knowing
    ## its table and section, and measured once
    lines*: seq[ShownLine]
    tables*: seq[ShownTable]
    pictures: seq[ShownPicture] ## those with a line shown
    chosen*: Option[About] ## what is shown on the pictures (`choosing`)
    sections*: seq[Section]
    hold*: Option[Hold]
      ## none: no section has a picture that the next points into, or it is too high (`heldRows`)
    widths*: seq[int]
      ## of each line, its width as drawn, or its table's or picture's if that is wider (as those move sideways as one)
    widest*: seq[int]
      ## the widest of the lines that slide together (`slideOf`), for each slide

  Place* = object ## a place of the cursor on its line
    first*, last*: int ## its columns, as drawn: from `first` up to `last`

const heldShare = 0.5
  ## the part of the window that a section staying at the top may take: a picture is drawn to fit it

func textRows*(room: Room): int =
  ## How many lines of a text a window shows (its last row is the status line).
  max(1, room.rows - 1)

func heldRows*(room: Room): int =
  ## The most lines that a section staying at the top may have.
  int(heldShare * float(room.textRows))

const foldStyle = styleName"fold"

const foldMarks: array[Fold, string] = ["+", "-", "="]
  ## a section's header's mark: folded `+` (Enter shows more), its selected `-` (more of it shown), all `=` (the most);
  ## `=` and `-` are the keys that show the cursor's section a step more or less (`+` and `_` every section)

func cursorRoom(drawing: Drawing): int =
  ## The columns the cursor adds to a line (`window.withCursor`): without colour, its `]` after the last column (its `[`
  ## is in the columns kept before a row).
  case drawing
  of dwColour: 0
  of dwPlain: 1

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
    parts:
      @[Part(blocks: @[Block(kind: lkText, text: lines.mapIt(it.widenedTo(room)))])]
  )

func pictureOf*(p: Picture): Laid =
  ## A picture: its lines (but its overview) hold no place of the cursor, and move sideways as one, as a table does
  ## (each as wide as the widest).
  Laid(
    parts: @[Part(blocks: @[Block(kind: lkPicture, picture: p, plain: p(none(About)))])]
  )

func titled*(t: Laid, title: Line, room: Room): Laid =
  ## The text under a title: its first line, which scrolls with it and holds no place of the cursor; in a window it runs
  ## to the room's edge, where it says (`fill`), else in the styles of its end (a title in `title` is a band across the
  ## window, if the theme gives it a background).
  let filled = title.anyIt(anyStyle(fillStyle) in it.styles)
  let ending = (if title.len > 0: title[^1].styles else: @[])
  let line =
    if filled or not room.widens:
      title.widenedTo(room)
    else:
      (title & @[filling("", ending)]).widenedTo(room)
  result.parts =
    @[Part(blocks: @[Block(kind: lkText, text: @[line], still: true)])] & t.parts

func tableOf*(
    r: Ruled,
    room: Room,
    things = none(Things),
    sorts = none(TableSorts),
    keys = none(seq[int]),
    about: seq[Option[About]] = @[],
    number = none(int),
): Laid =
  ## A table (`tabular.ruledRows`, laid out as it is printed, at its natural width: `unbounded`), its headings staying
  ## above its rows, its first column at the left.  In a window, its gaps are fitted to the room (`tabular.fitted`); its
  ## width allows for the cursor (`cursorRoom`).  Printed, it is as it is.  With `things`, each row shows the thing of
  ## its id; with `sorts`, its headings sort it; with `keys`, each row's place in the table's own order (otherwise
  ## where it is), so that a row is known wherever it is sorted to; with `about`, what each row is about on the
  ## text's picture, in the table's own order; with `number`, which of its section's tables it is, if some may be left
  ## out.
  let shown = (if room.widens: r.fitted(room) else: r)
  doAssert things.isNone or shown.grid.rows.allIt(it.id.isSome), "a thing for each row"
  doAssert keys.isNone or keys.get.len == shown.grid.rows.len, "a key for each row"
  let table = TableAt(
    columns: shown.columns,
    width:
      shown.lines.mapIt(it.line.drawnWidth(room)).foldl(max(a, b), 0) +
      cursorRoom(room.drawing),
    frozen: (if shown.columns.len > 1: shown.columns[1].first
    else: 0), # (the first column and the gap after it)
    things: things,
    ids: (if things.isSome: shown.grid.rows.mapIt(it.id.get) else: @[]),
    keys: keys.get(toSeq(0 ..< shown.grid.rows.len)),
    about: about,
    sorts: sorts,
    number: number,
  )
  Laid(parts: @[Part(blocks: @[Block(kind: lkTable, rows: shown.lines, table: table)])])

func lineCount(b: Block): int =
  case b.kind
  of lkText: b.text.len
  of lkPicture: b.plain.lines.len
  of lkTable: b.rows.len

func len*(t: Laid): int =
  ## How many lines the text has.
  for p in t.parts:
    for b in p.blocks:
      result += b.lineCount

const notHeadline = Headed(title: 0 .. -1) ## a line kept that is not a headline

func section*(
    t: Laid,
    name: string,
    kept: seq[int],
    heads: seq[Headed] = @[],
    selectable = false,
    points = false,
    lists: seq[string] = @[],
): Laid =
  ## The text as a section of its own, showing the lines `kept` (counted from its first) when folded (one at least: its
  ## header first), each a headline as `heads` says, in turn (none, or fewer: those after are not), its header marked
  ## before its title (at its start if it has none); `selectable`, its rows can be selected; `points`, its rows are
  ## about parts of the text's picture, which stays above them (`Hold`); `lists`, the subjects of the things they show.
  doAssert kept.len > 0, "a section shows its header when folded"
  doAssert heads.len <= kept.len, "a headline is a line kept"
  var heads = heads
  while heads.len < kept.len:
    heads.add notHeadline
  result.parts = @[
    Part(
      head: some(
        Head(
          name: name,
          kept: kept,
          heads: heads,
          selectable: selectable,
          points: points,
          lists: lists,
        )
      ),
      blocks: t.parts.mapIt(it.blocks).concat,
    )
  ]

func `&`*(a, b: Laid): Laid =
  ## One text after the other.
  result = a
  result.parts.add b.parts

func foldOf*(f: Choices, name: string, selectable: bool): Fold =
  ## What the section `name` shows: as chosen, or if not chosen all (`Choices.all`) or the selected; all only if it is
  ## `selectable`, otherwise shown (`fdSelected`: with nothing to select, all of it).
  let chosen = f.folds.getOrDefault(name, (if f.all: fdAll else: fdSelected))
  if chosen == fdAll and not selectable: fdSelected else: chosen

func foldOf*(f: Choices, s: Section): Fold =
  f.foldOf(s.name, s.selectable)

func withMark(line: Line, named: Slice[int], fold: Fold, drawing: Drawing): Line =
  ## A section's header, marked as it shows (`foldMarks`, in `fold`) and a space, before the spans `named` (at the start
  ## if there are none).  Without colour a space follows the name, for the cursor's `]` (`window.withCursor`).
  let (name, ends) = (if named.len > 0: (named.a, named.b + 1) else: (0, 0))
  let room = (if drawing == dwPlain and ends > name: @[span(" ")]
  else: @[])
  line[0 ..< name] & @[Span(text: foldMarks[fold], styles: @[foldStyle]), span(" ")] &
    line[name ..< ends] & room & line[ends ..^ 1]

func slideOf*(t: Folded, k: int): int =
  ## Which lines the line `k` moves sideways with: those of its section, by its number; text outside any (a title) goes
  ## with the first.
  t.lines[k].section.get(0)

func lastLine(t: Folded, section: int): int =
  ## The last line of a section, as shown.
  (if section < t.sections.high: t.sections[section + 1].first
  else: t.lines.len) - 1

func holdOf(t: Laid, shown: Folded, room: Room): Option[Hold] =
  ## The first section with a picture, if the next points into it and it is not too high.
  if shown.sections.len == 0:
    return
  let heads = t.parts.filterIt(it.head.isSome)
  for s, p in heads:
    if p.blocks.anyIt(it.kind == lkPicture):
      var last = s
      while last < heads.high and heads[last + 1].head.get.points:
        inc last
      let lines = shown.sections[s].kept[0] .. shown.lastLine(s)
      if last > s and lines.len <= room.heldRows:
        return some(Hold(lines: lines, last: shown.lastLine(last)))
      return

func isOverview(p: Pictured, line: int): bool =
  ## Whether the line of the picture is its overview.
  p.overview.isSome and line == 0

func widthOf(picture: seq[Line], room: Room): int =
  ## The width of a picture's every line: its widest's, as it moves sideways as one.
  picture.mapIt(it.drawnWidth(room)).foldl(max(a, b), 0)

func widestOf(t: Folded): seq[int] =
  ## Of each slide, its widest line (`Folded.widest`).
  result = newSeq[int](max(1, t.sections.len))
  for k, w in t.widths:
    let slide = t.slideOf(k)
    result[slide] = max(result[slide], w)

func shownAs(t: Laid, f: Option[Choices], room: Room): Folded =
  ## The text as shown in the room: with `f`, each section as it says (folded, its headline only), its header marked;
  ## without, every line as it is.
  var said = 0 # (the lines of text so far, shown or not)
  var tables = 0 # (and the tables)
  for p in t.parts:
    let fold =
      if p.head.isSome and f.isSome:
        some(f.get.foldOf(p.head.get.name, p.head.get.selectable))
      else:
        none(Fold)
    let owner =
      if p.head.isSome:
        let h = p.head.get
        result.sections.add Section(
          name: h.name,
          first: result.lines.len,
          selectable: h.selectable,
          lists: h.lists,
        )
        some(result.sections.high)
      else:
        none(int)
    var n = 0 # (the line in the part)
    for b in p.blocks:
      let together =
        case b.kind
        of lkPicture:
          b.plain.lines.widthOf(room)
        of lkText, lkTable:
          0
      var picture = none(int) # (as a table, below)
      var table = none(int)
        # (a table is shown once a line of it is: folded away, it is not)
      for k in 0 ..< b.lineCount:
        let at = n
        inc n
        var text = none(int)
        let overview = b.kind == lkPicture and b.plain.isOverview(k)
        if overview or b.kind == lkText and b.text[k].anyIt(it.text.strip.len > 0):
          text = some(said)
          inc said
        if fold == some(fdFolded) and at > p.head.get.kept[0] and
            at notin p.head.get.kept:
          continue
        var title = notHeadline.title
        if owner.isSome and at in p.head.get.kept:
          let h {.cursor.} = p.head.get
          var headed = h.heads[h.kept.find(at)]
          if at == h.kept[0] and headed.title.len > 0 and fold.isSome:
            # (after the mark and its space)
            headed.title = headed.title.a + 2 .. headed.title.b + 2
            for item in headed.items.mitems:
              item.spans = item.spans.a + 2 .. item.spans.b + 2
          result.sections[owner.get].kept.add result.lines.len
          result.sections[owner.get].heads.add headed
          title = headed.title
        var shown = ShownLine(table: table, section: owner, row: -1, said: text)
        case b.kind
        of lkText:
          shown.line = b.text[k]
          shown.still = b.still
        of lkPicture:
          if picture.isNone:
            result.pictures.add ShownPicture(picture: b.picture, drawn: b.plain)
            picture = some(result.pictures.high)
          shown.line = b.plain.lines[k]
          shown.still = not overview
          shown.picture = some((picture.get, k))
        of lkTable:
          if table.isNone:
            result.tables.add ShownTable(
              at: b.table, number: b.table.number.get(tables)
            )
            table = some(result.tables.high)
          shown.table = table
          let l = b.rows[k]
          shown.line = l.line
          shown.row = l.row
          shown.first =
            result.lines.len == 0 or result.lines[^1].table != table or
            result.lines[^1].row != l.row
          if l.row == -1 and result.tables[table.get].heading.isNone:
            result.tables[table.get].heading = some(result.lines.len)
        if fold.isSome and at == p.head.get.kept[0]:
          shown.line =
            shown.line.withMark(p.head.get.heads[0].title, fold.get, room.drawing)
        if title.len > 0 and b.kind == lkText:
          shown.stays = shown.line[0 .. title.b].drawnWidth(room) + 1
        result.lines.add shown
        result.widths.add max(
          [
            shown.line.drawnWidth(room),
            (if table.isSome: result.tables[table.get].at.width else: 0),
            (if overview: 0 else: together),
          ]
        )
      if b.kind == lkTable:
        inc tables
  result.hold = t.holdOf(result, room)
  result.widest = result.widestOf

func choosing*(t: Folded, chosen: Option[About], room: Room): Folded =
  ## The text with `chosen` shown on its pictures (none: nothing).
  result = t
  result.chosen = chosen
  for p in result.pictures.mitems:
    p.drawn = p.picture(chosen)
  let widths = result.pictures.mapIt(it.drawn.lines.widthOf(room))
  for k, l in result.lines.mpairs:
    if l.picture.isSome:
      let (at, line) = l.picture.get
      l.line = result.pictures[at].drawn.lines[line]
      l.inSight = result.pictures[at].drawn.inSight
      result.widths[k] =
        if result.pictures[at].drawn.isOverview(line):
          l.line.drawnWidth(room)
        else:
          widths[at]
  result.widest = result.widestOf

func folded*(t: Laid, f: Choices, room: Room): Folded =
  ## The text as the window shows it in the room: the folded sections their headlines only, each header marked as it
  ## shows (`foldMarks`).
  t.shownAs(some(f), room)

func lineSeen*(t: Folded, k, left: int, room: Room): Line =
  ## The line `k` when its slide is at `left` in the window: itself, but for a picture's overview, which says what part
  ## of the picture is in sight.
  if t.lines[k].picture.isSome:
    let (at, line) = t.lines[k].picture.get
    let drawn {.cursor.} = t.pictures[at].drawn
    if drawn.isOverview(line):
      return drawn.overview.get()(left ..< left + room.columns)
  t.lines[k].line

func hasOverview*(t: Folded): bool =
  ## Whether a picture shown has an overview, from which the cursor moves it.
  t.pictures.anyIt(it.drawn.overview.isSome)

func unfolded*(t: Laid, room = room(unbounded)): Folded =
  ## The text as it is laid out: every line, no header marked.
  t.shownAs(none(Choices), room)

func whole*(t: Laid): seq[Line] =
  ## The text as it is printed: its lines (laid out in a `boundless` room: nothing wrapped or widened).
  t.unfolded.lines.mapIt(it.line)

func heading*(t: Folded, k: int): Option[int] =
  ## The line of the headings of the table the line `k` is in, if it has them.
  let i = t.lines[k].table
  if i.isSome:
    t.tables[i.get].heading
  else:
    none(int)

func frozen*(t: Folded, k: int): int =
  ## The columns at the left of the line `k` that stay when the window is scrolled sideways (a table's first column
  ## and the gap after it, a headline's title and the space); none for any other line of text.
  let i = t.lines[k].table
  if i.isSome:
    t.tables[i.get].at.frozen
  else:
    t.lines[k].stays

func thingOf*(t: Folded, k: int): Option[Thing] =
  ## The thing the line `k` shows, if its table says (a row's lines, not the headings).
  let i = t.lines[k].table
  if i.isNone or t.lines[k].row < 0 or t.tables[i.get].at.things.isNone:
    return none(Thing)
  let tb {.cursor.} = t.tables[i.get].at
  some(Thing(subject: tb.things.get.subject, id: tb.ids[t.lines[k].row]))

func listed*(t: Folded, f: Choices, subject: string): Behind =
  ## The things of the subject that the text lists, as `f` shows the section that does: none of them folded, the
  ## selected alone; whatever there is, if it shows all, or no section lists any.
  for n, s in t.sections:
    if subject in s.lists:
      if f.foldOf(s) == fdAll:
        return
      var ids: seq[int64]
      for k, l in t.lines:
        if l.section == some(n) and l.first:
          let thing = t.thingOf(k)
          if thing.isSome and thing.get.subject == subject:
            ids.add thing.get.id
      return some(ids.sorted.deduplicate(isSorted = true))

func keyOf*(t: Folded, k: int): Option[int] =
  ## What the row the line `k` shows is: its place in its table's own order (none: not a row).
  let i = t.lines[k].table
  if i.isSome and t.lines[k].row >= 0:
    some(t.tables[i.get].at.keys[t.lines[k].row])
  else:
    none(int)

func aboutOf*(t: Folded, k: int): Option[About] =
  ## What the row the line `k` shows is about on the text's picture, if its table says.
  let key = t.keyOf(k)
  if key.isSome:
    let about {.cursor.} = t.tables[t.lines[k].table.get].at.about
    if key.get < about.len:
      return about[key.get]

func isHeader(t: Folded, k: int): bool =
  t.sections.anyIt(it.kept[0] == k)

func isHeadings*(t: Folded, k: int): bool =
  t.heading(k) == some(k)

func placeOf(line: Line, spans: Slice[int], room: Room): Place =
  ## The place of the spans `spans`: their columns as drawn.
  Place(
    first: line[0 ..< spans.a].drawnWidth(room),
    last: line[0 .. spans.b].drawnWidth(room),
  )

func headerPlace(line: Line, title: Slice[int], room: Room): Place =
  ## A header's mark and title (`withMark`: the mark, a space, then the spans `title`; the mark alone if it has none).
  if title.len == 0:
    line.placeOf(0 .. 0, room)
  else:
    line.placeOf(title.a - 2 .. title.b, room)

func cellPlaces(line: Line, columns: seq[ColumnAt], room: Room): seq[Place] =
  ## The cells of a table's line, where its columns are (`TableAt.columns`); the last as far as the line goes, and none
  ## if the line ends before it (a row whose last cell is empty).
  let width = line.drawnWidth(room)
  for k, c in columns:
    if k < columns.high:
      result.add Place(first: c.first, last: c.last)
    elif width > c.first:
      result.add Place(first: c.first, last: width)

func wholePlace(line: Line, room: Room, start = 0): seq[Place] =
  ## A line of text as one place (from its first span that is not blank, from the span `start`), so that the cursor
  ## stops on every line that says something, and scrolls through one wider than the window (`window.along`); none if
  ## it holds nothing.
  var first = start
  while first < line.len and line[first].text.strip.len == 0:
    inc first
  if first < line.len:
    result.add line.placeOf(first .. line.high, room)

func headedOf*(t: Folded, k: int): Headed =
  ## The line `k` as a headline: where its title and items are (`Headed`); a line that is not one has no title.
  let s = t.lines[k].section
  if s.isNone:
    return notHeadline
  let i = t.sections[s.get].kept.find(k)
  (if i >= 0: t.sections[s.get].heads[i] else: notHeadline)

func placesOf*(t: Folded, room: Room): seq[seq[Place]] =
  ## Of each line of the text, the places of the cursor on it, from the left: a header's mark and title, then the rest
  ## of its line, whole; another headline's title, then the rest; the cells of the first line of a row; or a line of
  ## text or a picture's overview, whole (none on a blank line, nor on a title or the rest of a picture).
  for k, l in t.lines:
    let h = t.headedOf(k)
    let after =
      # (the places after a headline's title)
      if h.items.len > 0:
        h.items.mapIt(l.line.placeOf(it.spans, room))
      else:
        wholePlace(l.line, room, start = (if h.title.len == 0: 1
          else: h.title.b + 1))
    result.add(
      if t.isHeader(k):
        @[headerPlace(l.line, h.title, room)] & after
      elif h.title.len > 0:
        @[l.line.placeOf(h.title, room)] & after
      elif l.table.isSome and l.first:
        cellPlaces(l.line, t.tables[l.table.get].at.columns, room)
      elif l.table.isNone and not l.still:
        wholePlace(l.line, room)
      else:
        @[]
    )

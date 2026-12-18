## A text laid out for the window (`window`), as deep as the document is: its title, then its parts, each a section (a
## name, the lines it shows folded, whether its rows can be selected) or text outside any, of blocks, each lines of text
## or a table (one record: its lines, each with the row it shows, where its columns are, the things its rows show and
## what its headings sort by).  Made by `textOf`, `tableOf`, `section`, `titled` and `&`, which put parts side by side
## and never number one part's lines from another's.  What the window moves over is the text as shown (`Folded`: its
## sections folded as chosen, each header marked, its lines one after another), made from the tree when it is shown, and
## the places of the cursor on each of its lines (`placesOf`).  Pure.

import std/[options, sequtils, strutils, tables]
import ../../../core/[line, tabular]

{.push raises: [].}

type
  Thing* = object
    ## a thing of a subject, that the window can open (a climb): its subject's name and its id (internal: never shown)
    subject*: string
    id*: int64

  Things* = object
    ## what a table's rows show: things of one subject (each row's `tabular.Row.id`), each named in one column
    subject*: string ## the subject's name ("climbs")
    column*: int ## the column that names them, from 0

  SortColumn* = object ## a heading that sorts its table
    column*: int
    key*: Option[string]
      ## the key of the subject of the table's things that orders them the same way (`nch summary --sort`), which a
      ## jump from the table keeps; none: no key does (an effort's time)

  TableSorts* = object ## what a table's headings sort by
    name*: string
      ## the table's, among those of the text, for the order chosen (`Choices.sorted`): "efforts/climbs"
    columns*: seq[SortColumn]

  Fold* = enum ## what a section shows
    fdFolded ## its headline (its lines kept), its header marked `+`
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
    sorts*: Option[TableSorts] ## what its headings sort by, if any do

  BlockKind = enum
    lkText ## lines of text, each moving whole
    lkTable ## a table

  Block = object
    case kind: BlockKind
    of lkText:
      text: seq[Line]
    of lkTable:
      rows: seq[RuledLine] ## its lines, each with the row it shows
      table: TableAt

  Head = object ## of a part that is a section, what the window knows of it
    name: string
    kept: seq[int]
      ## the lines it shows folded, from the part's first: its headline, its header first; those before it are shown too
    named: Slice[int]
      ## the spans of its header that name it (its mark goes before them; none: at the header's start)
    selectable: bool

  Part = object ## a section of a text, or text outside any
    head: Option[Head]
    blocks: seq[Block]

  Laid* = object ## a text laid out for the window
    title*: Option[Line] ## at the top of the window, whatever is shown under it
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

  ShownTable* = object ## a table as shown
    at*: TableAt
    heading*: Option[int]
      ## the line of its headings, in the text as shown; none: it has none (or they are folded away)

  Section* = object ## a section as shown
    name*: string
    first*: int ## its first line
    kept*: seq[int] ## its lines shown folded, its header first
    named: Slice[int] ## the spans of its header that name it, after its mark
    selectable*: bool
      ## its rows can be selected: it can show the selected alone (`fdSelected`), and what it opens is then the
      ## selection (`window.opening`)

  Folded* = object
    ## a text as the window shows it in a room: its sections folded as chosen, its lines one after another, each knowing
    ## its table and section, and measured once
    title*: Option[Line]
    lines*: seq[ShownLine]
    tables*: seq[ShownTable]
    sections*: seq[Section]
    widths*: seq[int]
      ## of each line, its width as drawn, or its table's if that is wider (as a table moves sideways as one)
    widest*: int ## the widest of them

  Place* = object ## a place of the cursor on its line
    first*, last*: int ## its columns, as drawn: from `first` up to `last`

const foldStyle = styleName"fold"

const foldMarks: array[Fold, string] = ["+", "-", "="]
  ## a section's header's mark: folded `+` (Enter shows more), its selected `-` (more of it shown), all `=` (the most);
  ## `=` and `-` are the keys that show the cursor's section a step more or less (`+` and `_` every section)

func cursorRoom*(drawing: Drawing): int =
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

func titled*(t: Laid, title: Line, room: Room): Laid =
  ## The text under a title (widened to the room where it says).
  result = t
  result.title = some(title.widenedTo(room))

func tableOf*(
    r: Ruled,
    room: Room,
    things = none(Things),
    sorts = none(TableSorts),
    keys = none(seq[int]),
): Laid =
  ## A table (`tabular.ruledRows`, laid out as it is printed, at its natural width: `unbounded`), its headings staying
  ## above its rows, its first column at the left.  In a window, its gaps are fitted to the room (`tabular.fitted`); its
  ## width allows for the cursor (`cursorRoom`).  Printed, it is as it is.  With `things`, each row shows the thing of
  ## its id; with `sorts`, its headings sort it; with `keys`, each row's place in the table's own order (otherwise
  ## where it is), so that a row is known wherever it is sorted to.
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
    sorts: sorts,
  )
  Laid(parts: @[Part(blocks: @[Block(kind: lkTable, rows: shown.lines, table: table)])])

func lineCount(b: Block): int =
  case b.kind
  of lkText: b.text.len
  of lkTable: b.rows.len

func len*(t: Laid): int =
  ## How many lines the text has, under its title.
  for p in t.parts:
    for b in p.blocks:
      result += b.lineCount

func section*(
    t: Laid, name: string, kept: seq[int], named = 0 .. -1, selectable = false
): Laid =
  ## The text as a section of its own, showing the lines `kept` (counted from its first) when folded (one at least: its
  ## header first), its header marked before the spans `named`, which name it (none: at its start); `selectable`, its
  ## rows can be selected.
  doAssert kept.len > 0, "a section shows its header when folded"
  result.title = t.title
  result.parts = @[
    Part(
      head: some(Head(name: name, kept: kept, named: named, selectable: selectable)),
      blocks: t.parts.mapIt(it.blocks).concat,
    )
  ]

func `&`*(a, b: Laid): Laid =
  ## One text after the other (the title the first's, if it has one).
  result = a
  if result.title.isNone:
    result.title = b.title
  result.parts.add b.parts

func whole*(t: Laid): seq[Line] =
  ## The text as it is printed: its title, then its lines (laid out in a `boundless` room: nothing wrapped or widened).
  result = (if t.title.isSome: @[t.title.get] else: @[])
  for p in t.parts:
    for b in p.blocks:
      case b.kind
      of lkText:
        result.add b.text
      of lkTable:
        result.add b.rows.mapIt(it.line)

func foldOf*(f: Choices, name: string, selectable: bool): Fold =
  ## What the section `name` shows: as chosen, or if not chosen all (`Choices.all`) or the selected; the selected only
  ## if it is `selectable`, otherwise all.
  let chosen = f.folds.getOrDefault(name, (if f.all: fdAll else: fdSelected))
  if chosen == fdSelected and not selectable: fdAll else: chosen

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

func shownAs(t: Laid, f: Option[Choices], room: Room): Folded =
  ## The text as shown in the room: with `f`, each section as it says (folded, its headline only), its header marked;
  ## without, every line as it is.
  result.title = t.title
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
          named:
            if h.named.len > 0 and fold.isSome:
              h.named.a + 2 .. h.named.b + 2 # (after the mark and its space)
            else:
              h.named,
          selectable: h.selectable,
        )
        some(result.sections.high)
      else:
        none(int)
    var n = 0 # (the line in the part)
    for b in p.blocks:
      var table = none(int)
        # (a table is shown once a line of it is: folded away, it is not)
      for k in 0 ..< b.lineCount:
        let at = n
        inc n
        if fold == some(fdFolded) and at > p.head.get.kept[0] and
            at notin p.head.get.kept:
          continue
        if owner.isSome and at in p.head.get.kept:
          result.sections[owner.get].kept.add result.lines.len
        var shown = ShownLine(table: table, section: owner, row: -1)
        case b.kind
        of lkText:
          shown.line = b.text[k]
        of lkTable:
          if table.isNone:
            result.tables.add ShownTable(at: b.table)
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
          shown.line = shown.line.withMark(p.head.get.named, fold.get, room.drawing)
        result.lines.add shown
        result.widths.add max(
          shown.line.drawnWidth(room),
          (if table.isSome: result.tables[table.get].at.width else: 0),
        )
  result.widest = result.widths.foldl(max(a, b), 0)

func folded*(t: Laid, f: Choices, room: Room): Folded =
  ## The text as the window shows it in the room: the folded sections their headlines only, each header marked as it
  ## shows (`foldMarks`).
  t.shownAs(some(f), room)

func unfolded*(t: Laid, room = Room(columns: unbounded)): Folded =
  ## The text as it is laid out: every line, no header marked.
  t.shownAs(none(Choices), room)

func tableAt*(t: Folded, k: int): Option[ShownTable] =
  ## The table the line `k` is in, if it is in one.
  if t.lines[k].table.isSome:
    some(t.tables[t.lines[k].table.get])
  else:
    none(ShownTable)

func heading*(t: Folded, k: int): Option[int] =
  ## The line of the headings of the table the line `k` is in, if it has them.
  let i = t.lines[k].table
  if i.isSome:
    t.tables[i.get].heading
  else:
    none(int)

func frozen*(t: Folded, k: int): int =
  ## The columns at the left of the line `k` that stay when the window is scrolled sideways (a table's first column
  ## and the gap after it); none for a line of text.
  let i = t.lines[k].table
  if i.isSome:
    t.tables[i.get].at.frozen
  else:
    0

func thingOf*(t: Folded, k: int): Option[Thing] =
  ## The thing the line `k` shows, if its table says (a row's lines, not the headings).
  let tb = t.tableAt(k)
  if tb.isSome and tb.get.at.things.isSome and t.lines[k].row >= 0:
    some(
      Thing(subject: tb.get.at.things.get.subject, id: tb.get.at.ids[t.lines[k].row])
    )
  else:
    none(Thing)

func keyOf*(t: Folded, k: int): Option[int] =
  ## What the row the line `k` shows is: its place in its table's own order (none: not a row).
  let i = t.lines[k].table
  if i.isSome and t.lines[k].row >= 0:
    some(t.tables[i.get].at.keys[t.lines[k].row])
  else:
    none(int)

func isHeader*(t: Folded, k: int): bool =
  t.sections.anyIt(it.kept[0] == k)

func isHeadings*(t: Folded, k: int): bool =
  t.heading(k) == some(k)

func placeOf(line: Line, spans: Slice[int], room: Room): Place =
  ## The place of the spans `spans`: their columns as drawn.
  Place(
    first: line[0 ..< spans.a].drawnWidth(room),
    last: line[0 .. spans.b].drawnWidth(room),
  )

func headerPlace(line: Line, named: Slice[int], room: Room): Place =
  ## A header's mark and name (`withMark`: the mark, a space, then the spans `named`; the mark alone if it has none).
  if named.len == 0:
    line.placeOf(0 .. 0, room)
  else:
    line.placeOf(named.a - 2 .. named.b, room)

func cellPlaces(line: Line, columns: seq[ColumnAt], room: Room): seq[Place] =
  ## The cells of a table's line, where its columns are (`TableAt.columns`); the last as far as the line goes, and none
  ## if the line ends before it (a row whose last cell is empty).
  let width = line.drawnWidth(room)
  for k, c in columns:
    if k < columns.high:
      result.add Place(first: c.first, last: c.last)
    elif width > c.first:
      result.add Place(first: c.first, last: width)

func wholePlace(line: Line, room: Room): seq[Place] =
  ## A line of text wider than the window, as one place (from its first span that is not blank), so that the cursor
  ## can reach it and scroll through it (`window.along`); none if it fits, or holds nothing.
  if line.drawnWidth(room) <= room.columns:
    return
  var first = 0
  while first < line.len and line[first].text.strip.len == 0:
    inc first
  if first < line.len:
    result.add line.placeOf(first .. line.high, room)

func placesOf*(t: Folded, room: Room): seq[seq[Place]] =
  ## Of each line of the text, the places of the cursor on it, from the left: a header's, the cells of the first line
  ## of a row, or a line of text wider than the window, whole.
  for k, l in t.lines:
    result.add(
      if t.isHeader(k):
        @[headerPlace(l.line, t.sections[l.section.get].named, room)]
      elif l.table.isSome and l.first:
        cellPlaces(l.line, t.tables[l.table.get].at.columns, room)
      elif l.table.isNone:
        wholePlace(l.line, room)
      else:
        @[]
    )

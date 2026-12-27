## The summary's text for a thing: its title, then each section's block (`blocks`) laid out for the window
## (`ui/window`): its lines widened to the window where they say, its tables unlined, at their natural width (the window
## scrolls sideways), their numbers to the right.  The vertical space is placed from the shape of the text, so that
## every section is spaced alike: a blank line before each section, and before each table (but none between a headline
## and the table under it, which it is about, nor between two tables side by side, which are read as one); none after a
## table, so that what follows it in its section goes on from it, as it does folded (the ride's tags); a section writes
## none of its own.  A headline is its name in `em` and a colon, then what follows (`blocks.headline`).  Folded in the
## window, a section shows its headlines, the first its header, marked before its name (or its first line, if it has
## none).  A section whose rows can be selected (a table of things, or one with a row selected:
## `window.Section.selectable`) can show its selected rows alone, even when that is all of them or none, as it says what
## Enter opens: its tables laid out with those only, a table with none left out (`window.foldOf`); any other section is
## shown or folded, `-` or `+`.  Without colour, its lines of text are `tabular.plainLead` columns in, as its tables'
## rows are, so that they line up (and a header has room for the window's cursor).  Printed, it is the same text in a
## room without a width (`boundless`: nothing widened).  Pure.

import std/[options, sequtils, tables]
import ../../../core/[line, tabular]
import ../../library/ui/[laidout, vocabulary]
import ./blocks

{.push raises: [].}

const sourceStyle = styleName"source"

type Shown* = object ## a section's block, for this thing
  name*: string
  pieces*: seq[Piece]

type Keyed = object
  ## a section's piece, and if it is a table each row's place in the table's own order (`laidout.keyOf`), wherever it
  ## is sorted to
  piece: Piece
  number: int ## which of the section's pieces it is, whichever are shown
  keys: seq[int]

func keyed(p: Piece, number: int): Keyed =
  Keyed(
    piece: p,
    number: number,
    keys: (if p.kind == bkTable: toSeq(0 ..< p.grid.rows.len) else: @[]),
  )

func tableRows(p: Piece, drawing: Drawing): Ruled =
  ## The table, unlined, at its natural width.
  ruledRows(p.grid, room(unbounded, drawing))

func tableName(section: string, p: Piece): string =
  ## A table's name, for the order chosen (`window.TableSorts.name`): its section's and its things' ("efforts/climbs"),
  ## so a section has one table that sorts of each subject (`document` checks).
  doAssert p.things.isSome, "a table that sorts shows things"
  section & "/" & p.things.get.subject

func tableIn(k: Keyed, room: Room, section: string): Laid =
  ## The table laid out for the window, its rows knowing their things and what they are, its lines what its headings
  ## sort by.
  let p = k.piece
  let sorts =
    if p.sorts.len > 0:
      some(TableSorts(name: tableName(section, p), columns: p.sorts.mapIt(it.heading)))
    else:
      none(TableSorts)
  tableOf(
    tableRows(p, room.drawing),
    room,
    p.things,
    sorts,
    some(k.keys),
    p.about,
    some(k.number),
  )

func isSelected(r: Row): bool =
  selectedStyle in r.styles

func selectable(s: Shown): bool =
  ## Whether the section's rows can be selected: a table of things that a selection holds (`Things.all`: it does not),
  ## or one with a row selected.
  let tables = s.pieces.filterIt(it.kind == bkTable)
  tables.anyIt(it.things.isSome and not it.things.get.all) or
    tables.anyIt(it.grid.rows.anyIt(it.isSelected))

func sortedBy(k: Keyed, section: string, choices: Choices): Keyed =
  ## The table in the order chosen for it (`Choices.sorted`), its rows with their things and keys (the window marks the
  ## heading: `sorted`); otherwise as it is.
  let p = k.piece
  if p.kind != bkTable or p.sorts.len == 0:
    return k
  let name = tableName(section, p)
  if name notin choices.sorted:
    return k
  let by = choices.sorted.getOrDefault(name)
  let c = p.sorts.filterIt(it.heading.column == by.column)
  if c.len == 0:
    return k
  doAssert c[0].orders.isSome, "a table's orders are known before it is laid out"
  let orders = c[0].orders.get
  let order = (if by.reversed: orders.worse else: orders.better)
  let shown = order & toSeq(0 ..< p.grid.rows.len).filterIt(it notin order)
  result = k
  result.piece.grid.rows = shown.mapIt(p.grid.rows[it])
  result.keys = shown.mapIt(k.keys[it])

func selectedOnly(k: Keyed): seq[Keyed] =
  ## The table with its selected rows only (and its headings, and the rows' keys); none if none is selected.
  let kept =
    toSeq(0 ..< k.piece.grid.rows.len).filterIt(k.piece.grid.rows[it].isSelected)
  if kept.len > 0:
    var g = k.piece.grid
    g.rows = kept.mapIt(g.rows[it])
    result.add Keyed(
      piece: piece(g, k.piece.things, k.piece.sorts, k.piece.about),
        # (the headings that sort it; it is in its order already)
      number: k.number,
      keys: kept.mapIt(k.keys[it]),
    )

func fromSource(p: Piece, source: Option[Thing]): Piece =
  ## The table with the rows that show `source` (the thing the summary was opened from) in `source`.
  result = p
  if p.kind != bkTable or source.isNone or p.things.isNone or
      p.things.get.subject != source.get.subject:
    return
  for r in result.grid.rows.mitems:
    if r.id == some(source.get.id):
      r.styles = @[sourceStyle] & r.styles

func lists(s: Shown): seq[string] =
  ## The subjects of the things its tables show.
  for p in s.pieces:
    if p.kind == bkTable and p.things.isSome:
      result.add p.things.get.subject

func points(s: Shown): bool =
  ## Whether its rows are about parts of the thing's picture (which stays above them: `laidout.Hold`).
  s.pieces.anyIt(it.kind == bkTable and it.about.len > 0)

func pictureIn(
    p: Piece, s: Shown, room: Room, indent: Line, source: Option[Thing]
): Laid =
  ## The picture, `indent` in, drawn so that its section is no higher than what stays at the top of a window may be.
  let others = s.pieces.countIt(it.kind in {bkHeadline, bkLine})
  let by = indent.drawnWidth(room)
  let picture = p.draw(
    if room.columns < unbounded:
      room.columns - by
    else:
      unbounded,
    if room.rows < unbounded:
      room.heldRows - others
    else:
      unbounded,
    source,
  )
  pictureOf(
    proc(chosen: Option[About]): Pictured =
      let p = picture(chosen)
      Pictured(
        lines: p.lines.mapIt(indent & it),
        marked: p.marked,
        inSight: p.inSight.map(
          func (c: Slice[int]): Slice[int] =
            c.a + by .. c.b + by
        ),
        overview: p.overview.map(
          func (o: Overview): Overview =
            result = proc(seen: Slice[int]): Line =
              indent & o(seen.a - by .. seen.b - by)
        ),
      )
  )

func document*(
    title: Line,
    sections: seq[Shown],
    room: Room,
    choices: Choices,
    source = none(Thing),
): Laid =
  ## The text of a thing for a window `room` wide: its title, then its sections, spaced, each as `choices` says (the
  ## sections' states and the tables' orders), the rows that show `source` (the thing it was opened from) in `source`.
  let blankLine = textOf(@[newSeq[Span]()], room)
  let indent = rowIndent(room.drawing)
  result = textOf(@[], room).titled(title, room)
  for s in sections:
    var part = textOf(@[], room)
    var first = true # (a blank line before each section)
    var headline = false # (the last piece a headline, with no blank after it)
    var afterTable = false # (the last piece a table: one straight after it joins it)
    var kept: seq[int] # (its headlines, shown folded)
    var heads: seq[Headed] # (where each headline's title and items are)
    let selectable = s.selectable
    let names = s.pieces.filterIt(it.kind == bkTable and it.sorts.len > 0).mapIt(
        tableName(s.name, it)
      )
    doAssert names.deduplicate.len == names.len,
      "two tables that sort in " & s.name &
        " show one subject: they would share an order"
    var sorted: seq[Keyed]
    for number, p in s.pieces:
      sorted.add p.fromSource(source).keyed(number).sortedBy(s.name, choices)
    let pieces =
      if selectable and choices.foldOf(s.name, selectable) == fdSelected:
        sorted.mapIt(
          if it.piece.kind == bkTable:
            it.selectedOnly
          else:
            @[it]
        ).concat
      else:
        sorted
    for k in pieces:
      let p = k.piece
      case p.kind
      of bkHeadline:
        afterTable = false
        if first:
          part = part & blankLine
        var headed = Headed(title: indent.len ..< indent.len + p.titleOf.len)
        var at = headed.title.b + 1
        for item in p.items:
          inc at # (the space before it)
          headed.items.add HeadItem(spans: at ..< at + item.line.len, jump: item.jump)
          at += item.line.len
        heads.add headed
        kept.add part.len
        part = part & textOf(@[indent & p.lineOf], room)
        headline = true
      of bkLine:
        afterTable = false
        if first:
          part = part & blankLine
        headline = false
        part = part & textOf(@[indent & p.line], room)
      of bkDrawing:
        afterTable = false
        if first:
          part = part & blankLine
        headline = false
        part = part & p.pictureIn(s, room, indent, source)
      of bkTable:
        if not afterTable and (first or not headline):
          part = part & blankLine
        headline = false
        part = part & k.tableIn(room, s.name)
        afterTable = true
          # (what follows a table goes on from it, as headlines do folded)
      first = false
    if part.len > 0:
      if kept.len == 0:
        kept.add 1 # (the line after the blank before the section)
      result = result & part.section(s.name, kept, heads, selectable, s.points, s.lists)

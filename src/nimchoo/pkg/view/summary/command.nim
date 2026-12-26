## `nch` alone: the selected activities one at a time, in the window (`ui/pager`), over the page of the subjects: a
## title (the thing as the subject says it: `subject.Pick`), then the sections the packages that know it contribute
## (`summary/sections`, laid out by `layout`).  The keys scroll the window, and `n` and `p` page through the selection
## in its order.  Enter on a thing a table names (a climb in a ride's efforts: `window.Things`) shows its summary over
## this one (a stack, `Stacked`), among the selection of its kind if its section shows the selected (`-`), among all
## if it shows all (`=`), sorted as its table is if that is by a key of the subject (`ranked`), and Esc goes back to
## where the window was.  Under the first summary is the page of the subjects (`homeSections`: each that has a
## summary, a section of its things, the selected in `select`, folded until opened), which Esc reaches, opened on the
## row of the thing it came from (`window.openedOn`), so that Enter goes back to it; it opens a thing as any table
## of things does, and Esc there leaves.  With nothing selected, the window opens on it.  Nothing changes the
## selection.  Printed (`nch --no-window`, or no terminal), every selected activity, one after another, as the window
## would show it were it as large as the thing.  The sections are in the order the packages are built, the more
## fundamental first (the ride, then its efforts).

import std/[algorithm, options, sequtils, sets, strutils, tables]
import ../../../core/[errors, extension, globals, line, markup, tabular]
import ../../library/args/usage
import ../../library/lookup/lookup
import ../../library/ui/[inset, laidout, pager, units, vocabulary, window]
import ../../resource/db/store
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]
import ../../registry/upkeep/upkeep
import ./[blocks, layout, sections]

{.push raises: [].}

const commandName = "nch" ## what the log and a failure name it by
const defaultSubject* = "activities" ## the subject `nch` opens on
const homeName = "subjects" ## the page of the subjects, in the status line's path

const intro* = @[
  ~"With no command, the activities of the selection (see `nch activities --select`), one at a time, in the selection's order: the thing on its first line, then its sections.  On a terminal, in a window with a cursor on a cell or a section's header, that the arrows and the mouse's wheel move, the window following it (text is selected with Shift held); `k` and `j` move the window a line, `h` and `l` sideways, space, PgDn and PgUp a page, Home and End to the ends, the cursor kept in sight; on the sparkline over a ride's profile, the left and right arrows move the profile; `/` looks for a text in all of the page, opening the section it is in (then `n` and `p` go to the next match and the one before, until Esc); space at the end of a thing, or `n`, the next thing, `p` the one before (Shift-Right and Shift-Left too), Shift-Home the first and Shift-End the last; Tab and Shift-Tab move the cursor from header to header, Enter on a header steps its section from folded (its headline only, marked `+`) to its selected rows (`-`, if its rows can be selected; where a section opens) to all its rows (`=`) and back to folded, `=` shows the section the cursor is in a step more and `-` a step less (`+` and `_` every section), and a section stays as it was left from thing to thing; Enter on a heading that sorts (in the theme's `sort`), or on a cell under it, sorts its table by it, the better first, and again the other way (the heading in `sorted`; a ride's efforts by the climb's name, length, gain or gradient, a climb's by each place or the ride); Enter on a name that opens (in `jump`: a climb in a ride's efforts, a ride in a climb's or a tag's, a ride's tag, which opens among all the tags) shows its summary over this one, among the selection of its kind if its section shows the selected (`-`), among all of them if it shows all (`=`), in the order of its table if that is sorted by a key of the kind, the row of the thing you came from in `source` with the cursor at its start (its section shown a step more if it did not show it), the selection unchanged, and Esc or Backspace goes back to where you were.  Under the first is the page of the subjects (with nothing selected, the window opens on it): each subject a section of its things, folded, the selected in the selection's colour, opened on the row of the thing you came from, so that Enter goes back to it; Esc there leaves.  `m` shows a small map of the ride, climb or segment over the page, with the names of the places round it, on every page until `m` hides it (on a page of another kind, of the ride, climb or segment that the cursor's row names): a ride's whole route, the part that the cursor's row is about bright (a heart-rate zone in its colour, where the ride was mostly in it); a climb or a segment with the roads you have ridden round it (where they would fill the map, the most ridden); a green disc where it starts and a red one where it finishes (of a ride, those of the part if there is one), the green alone if they are in one place.  `M` opens a map of the ride, climb or segment in the browser, whatever is selected (the server it needs is started if none is running, and stays until `nch map --stop`).  `?` shows the keys, `q` leaves the last page on the screen.  Elsewhere (`nch --no-window`, a pipe), every selected activity printed whole, one after another."
] ## what the usage of `nch` says of it

proc sectionTable*(g: Globals, room: Room): seq[Line] {.nimcall, raises: [].} =
  ## The sections, as a table for the usage of `nch` (from the registry), those of a subject together, in their order.
  var table = grid(@["subject", "section", "what it shows"])
  for s in g.extensions.get(summarySectionPoint).sortedByIt(it.subject):
    table.rows.add row(@[plain(s.subject), plain(s.name), s.summary])
  tableLines(table, room)

type Chosen* = object
  ## the subject, its things and their order, and its sections in order
  subject*: Subject
  picking*: Picking
  order*: Option[Sorting] ## none: the things' own
  sections*: seq[SummarySection]
  extensions*: Extensions
    ## what the packages contributed (a section may read a point of its own)

func summarised(g: Globals): seq[Subject] =
  ## The subjects that have a summary (sections, and their things one by one): the one `nch` opens on first, then the
  ## others in the order they were contributed.
  let named = g.extensions.get(summarySectionPoint).mapIt(it.subject)
  let all = g.extensions.get(subjectPoint).filterIt(it.pick.isSome and it.name in named)
  all.filterIt(it.name == defaultSubject) & all.filterIt(it.name != defaultSubject)

proc choose*(
    g: Globals, name: string, sort = none(tuple[key: string, reversed: bool])
): Chosen =
  ## The subject `name` (one that has a summary), its sections, and the order of `sort` (a key of the subject, the
  ## other way round if it says so); none: the things' own.
  let subject = g.extensions.get(subjectPoint).filterIt(it.name == name)
  doAssert subject.len == 1 and subject[0].pick.isSome, "a subject with a summary"
  let s = subject[0]
  var order = none(Sorting)
  if sort.isSome:
    doAssert s.pick.get.sorts.isSome,
      "a table is sorted by a key of its things' subject"
    order = sortingOf(
      s.pick.get.sorts.get.keys(g.extensions.get(valuePoint)), @[sort.get.key]
    )
    doAssert order.isSome, "a table is sorted by a key of its things' subject"
    if sort.get.reversed:
      order = some(order.get.reversed)
  Chosen(
    subject: s,
    picking: s.pick.get,
    order: order,
    sections: g.extensions.get(summarySectionPoint).filterIt(it.subject == s.name),
    extensions: g.extensions,
  )

proc pagesOf*(st: Session, c: Chosen, all: bool): seq[Pick] {.raises: [StoreError].} =
  ## The things a summary pages through: the selection, or `all`, in the order.
  let picks = (if all: c.picking.all(st) else: c.picking.selection(st))
  if c.order.isNone:
    return picks
  let place = c.picking.sorts.get
    .rank(st, picks.mapIt(it.id), c.order.get).pairs.toSeq
    .mapIt((it[1], it[0])).toTable
  picks.sortedByIt(place.must(it.id))

func title*(p: Pick): Line =
  ## The first line of a thing's text: the thing as the subject says it.
  ~"<title {p.label}>"

proc ranked(
    st: Session, ext: Extensions, p: blocks.Piece
): blocks.Piece {.raises: [StoreError].} =
  ## The table with the orders of its rows by each heading that sorts by a key, as the subject of its things orders
  ## them (`Picking.rank`, both ways), so that a summary opened from it pages through them as the table shows them.
  result = p
  if p.kind != bkTable:
    return
  for c in result.sorts.mitems:
    if c.orders.isSome:
      continue
    doAssert c.heading.key.isSome, "a heading sorts by a key, or its section ranks it"
    let things = p.things.get
    let subject = ext.get(subjectPoint).filterIt(it.name == things.subject)
    doAssert subject.len == 1 and subject[0].pick.isSome,
      "a table's things are of a subject with a summary"
    doAssert subject[0].pick.get.sorts.isSome,
      "a heading sorts by a key of its things' subject"
    let sorts = subject[0].pick.get.sorts.get
    let order = sortingOf(sorts.keys(ext.get(valuePoint)), @[c.heading.key.get])
    doAssert order.isSome, "a heading sorts by a key of its things' subject"
    let shows = p.grid.rows.mapIt(it.id.get)
    let ids = shows.deduplicate
    func rows(ordered: seq[int64]): seq[int] =
      for id in ordered:
        for r, thing in shows:
          if thing == id:
            result.add r

    c.orders = some(
      Orders(
        better: rows(sorts.rank(st, ids, order.get)),
        worse: rows(sorts.rank(st, ids, order.get.reversed)),
      )
    )

proc readSections(
    st: Session, c: Chosen, id: int64
): seq[Shown] {.raises: [StoreError].} =
  ## What each section has to show of the thing `id` (those with nothing left out), its tables' orders known, read in
  ## one transaction.
  st.reading:
    for s in c.sections:
      let pieces = s.read(st, c.extensions, id)
      if pieces.len > 0:
        var shown: seq[blocks.Piece]
        for p in pieces:
          shown.add ranked(st, c.extensions, p)
        result.add Shown(name: s.name, pieces: shown)

proc homeSections*(g: Globals, st: Session): seq[Shown] {.raises: [StoreError].} =
  ## The page of the subjects: of each that has a summary, a section named for it, its headline how many things it
  ## has and how many are selected, then a table of them all (with no heading: the headline says it) in its own order, the selected in `select`, each row
  ## the thing, which the window opens.  Read in one transaction.
  st.reading:
    for s in g.summarised:
      let all = s.pick.get.all(st)
      let selected = s.pick.get.selection(st).mapIt(it.id).toHashSet
      var table = grid(@[""])
      for p in all:
        table.rows.add row(
          @[plain(p.label)], selectedIf(p.id in selected), id = some(p.id)
        )
      result.add Shown(
        name: s.name,
        pieces: @[
          headline(
            s.name, plain(count(all.len)), note(~"{count(selected.len)} selected")
          ),
          piece(table, some(Things(subject: s.name, column: 0))),
        ],
      )

proc printedLines*(
    st: Session, c: Chosen, picks: seq[Pick], room: Room
): seq[Line] {.raises: [StoreError].} =
  ## Every thing, one after another (a blank line between), as it is printed.
  for i, p in picks:
    if i > 0:
      result.add ~""
    let sections = readSections(st, c, p.id)
    let all = Choices(folds: sections.mapIt((it.name, fdAll)).toTable) # (every row)
    result.add document(title(p), sections, room.boundless, all).whole

type
  StackKind = enum
    skHome ## the page of the subjects
    skThings ## a summary: a subject's things, one at a time

  Stacked = object
    ## a page on the stack, where the window was on it (to come back to), and the thing it was opened from, whose rows
    ## are marked (`layout.document`; none: the first, or opened from the page of the subjects)
    view: Option[View]
    source: Option[Thing]
    case kind: StackKind
    of skHome:
      discard
    of skThings:
      chosen: Chosen
      all: bool ## its subject's things, not its selection
      picks: seq[Pick]
      at: int ## which is shown

func named(s: Stacked): string =
  ## The page, as the status line's path says it: "subjects", "climbs", "climbs all by gain reversed".
  case s.kind
  of skHome:
    result = homeName
  of skThings:
    result = s.chosen.subject.name & (if s.all: " all" else: "")
    let order = s.chosen.order
    if order.isSome:
      result.add " by " & order.get.mapIt($it).join(" ")
      if order.get[0].reversed:
        result.add " reversed"

func thingOf(s: Stacked): Thing =
  ## The thing a summary shows.
  Thing(subject: s.chosen.subject.name, id: s.picks[s.at].id)

proc ownKeys(g: Globals, thing: Thing): seq[OwnKey] =
  ## The keys that show the thing in another view (`subject/keys`).
  proc own(k: ThingKey): OwnKey =
    OwnKey(
      key: k.key,
      does: k.does,
      act: proc(): Line =
        let why = k.open(g, thing.subject, thing.id)
        if why.isSome:
          ~"<bad could not open {k.does}>: " & why.get
        else:
          ~"<good opened> {k.does}",
    )

  for k in g.extensions.get(thingKeyPoint):
    if thing.subject in k.subjects(g.extensions):
      result.add own(k)

proc insetsOf*(g: Globals, st: Session, page: Option[Thing]): seq[Inset] =
  ## The pictures to show over a page (`summary/insets`): of its own thing, or if it has none (a tag's, the subjects'),
  ## of the thing that the cursor's row names, where that has one (a ride).
  let all = g.extensions.get(summaryInsetPoint)
  let own = all.filterIt(page.isSome and it.subject == page.get.subject).mapIt(it.key)
  proc insetOf(kinds: seq[SummaryInset]): Inset =
    # (the same picture, of each subject that has it)
    let does = kinds[0].does & (if own.len > 0: " of it" else: " of what the row names")
    Inset(
      name: kinds[0].name,
      key: kinds[0].key,
      does: does,
      page: (if own.len > 0: page else: none(Thing)),
      subjects: kinds.mapIt(it.subject),
      draw: proc(t: Thing, columns, rows: int): Picture =
        try:
          st.reading:
            result =
              kinds.filterIt(it.subject == t.subject)[0].draw(st, t.id, columns, rows)
        except StoreError as e:
          result = saying(~"<bad could not draw {does}>: {e.msg}"),
    )

  for key in (if own.len > 0: own else: all.mapIt(it.key).deduplicate):
    result.add insetOf(all.filterIt(it.key == key))

proc browse(
    g: Globals, st: Session, stack: var seq[Stacked], w: var Opened
) {.raises: [StoreError].} =
  ## The pages of the stack in the window, the last shown, until `q` (or Esc on the page of the subjects, the first).
  ## `n` and `p` page through a summary's things; Enter on a thing's name opens its summary over the page, among the
  ## selection or all (`Opening.all`); Esc goes back, to the page of the subjects opened on the thing left.  A
  ## section's state is kept by page (by subject: two subjects may each have a section "efforts", and a subject's
  ## selection and all open differently).
  var folds =
    {homeName: Choices(folds: g.summarised.mapIt((it.name, fdFolded)).toTable)}.toTable
  while true:
    let shown = stack[^1]
    let name = shown.named
    let (t, drawn, around) =
      case shown.kind
      of skHome:
        (
          ~"<title {homeName}>",
          homeSections(g, st),
          window.Around(insets: insetsOf(g, st, none(Thing))),
        )
      of skThings:
        (
          title(shown.picks[shown.at]),
          readSections(st, shown.chosen, shown.picks[shown.at].id),
          window.Around(
            path: stack.mapIt(it.named),
            place: some((shown.at, shown.picks.len)),
            own: ownKeys(g, shown.thingOf),
            insets: insetsOf(g, st, some(shown.thingOf)),
          ),
        )
    let laid = proc(room: Room, folds: Choices): Laid =
      document(t, drawn, room, folds, shown.source)
    var kept =
      folds.getOrDefault(name, Choices(all: shown.kind == skThings and shown.all))
    let left = w.browse(laid, around, kept, shown.view, shown.source)
    folds[name] = kept
    stack[^1].view = none(View)
    case left.move
    of mvNext:
      stack[^1].at += 1
    of mvPrevious:
      stack[^1].at -= 1
    of mvFirst:
      stack[^1].at = 0
    of mvLast:
      stack[^1].at = shown.picks.high
    of mvBack:
      stack.setLen(stack.len - 1)
      if stack[^1].kind == skHome:
        # (opened on the thing left, its section shown as far as it takes, so that Enter goes back to it)
        stack[^1].view = none(View)
        stack[^1].source = some(shown.thingOf)
    of mvEnter:
      stack[^1].view = some(left.view) # (to come back to, or to stay at)
      let o = left.opening.get
      let c = choose(g, o.thing.subject, o.sort)
      var picks: seq[Pick]
      st.reading:
        picks = pagesOf(st, c, o.all)
      let at = picks.mapIt(it.id).find(o.thing.id)
      if at >= 0:
        # (otherwise it is retired: shown, but in neither list)
        let source =
          case shown.kind
          of skHome:
            none(Thing)
          of skThings:
            some(shown.thingOf)
        stack.add Stacked(
          kind: skThings, chosen: c, all: o.all, picks: picks, at: at, source: source
        )
    else:
      return

proc run*(g: Globals): int {.nimcall, raises: [].} =
  ## `nch` alone; returns the exit status.
  let c = choose(g, defaultSubject)
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, commandName, e.msg)
  try:
    # (what the sections read, and the values a ride's shows, brought up to date first: then they only read)
    var read: seq[string]
    for s in g.extensions.get(summarySectionPoint):
      read.add s.tables # (every subject's: a summary may open another's)
    for i in g.extensions.get(summaryInsetPoint):
      read.add i.tables
    for v in g.extensions.get(valuePoint):
      if v.inRide:
        read.add v.tables
    let said = upkept(g, st, commandName, read)
    var picks: seq[Pick]
    st.reading:
      picks = pagesOf(st, c, all = false)
    var w = openWindow(g, byDefault = true)
    if w.isNone:
      if picks.len == 0:
        g.warn emptyText(c.subject) # (nothing to show is no failure)
      else:
        g.showAll(osOut, printedLines(st, c, picks, g.room(osOut)))
    else:
      var stack = @[Stacked(kind: skHome)]
      if picks.len > 0:
        stack.add Stacked(kind: skThings, chosen: c, picks: picks)
      try:
        browse(g, st, stack, w.get)
      finally:
        closeWindow(g, w.get, none(Line))
    for l in said:
      g.warn(l)
    exitOk
  except StoreError as e:
    failure(g, commandName, e.msg)
  finally:
    st.close()

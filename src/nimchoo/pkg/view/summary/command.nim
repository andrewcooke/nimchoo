## `nch` alone: the selected activities one at a time, in the window (`ui/pager`), over the page of the subjects: a
## title (the thing as the subject says it: `subject.Pick`), then the sections the packages that know it contribute
## (`summary/sections`, laid out by `layout`).  The keys scroll the window, and `n` and `p` page through the selection
## in its order.  Enter on a thing a table names (a climb in a ride's efforts: `laidout.Things`) shows its summary over
## this one (a stack, `Stacked`), among the selection of its kind if its section shows the selected (`-`), among all
## if it shows all (`=`), sorted as its table is if that is by a key of the subject (`ranked`), and Esc goes back to
## where the window was.  Under the first summary is the page of the subjects (`homeSections`: each that has a
## summary, a section of its things, the selected in `select`, folded until opened), which Esc reaches, opened on the
## row of the thing it came from (`window.openedOn`), so that Enter goes back to it; it opens a thing as any table
## of things does, and Esc there leaves.  With nothing selected, the window opens on it.  Nothing changes the
## selection.  Printed (`nch --no-window`, or no terminal), every selected activity, one after another, as the window
## would show it were it as large as the thing.  The sections are in the order the packages are built, the more
## fundamental first (the ride, then its efforts).

import std/[algorithm, options, sequtils, strutils, tables]
import ../../../core/[errors, extension, globals, line, markup, tabular]
import ../../library/args/usage
import ../../library/lookup/lookup
import ../../library/ui/[bindings, inset, keyhelp, laidout, pager, pages, units, window]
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
  ~"With no command, the activities of the selection (see `nch activities --select`), one at a time, in the selection's order: the thing on its first line, then its sections.  On a terminal they are in a window with a cursor, whose keys are below; elsewhere (`nch --no-window`, a pipe), every one is printed whole, one after another.",
  ~"A section's mark says what it shows: `+` its headline only, `-` its selected rows, `=` all its rows.  It stays as you left it from thing to thing.",
  ~"A heading in the theme's `sort` sorts its table, the better first, and again the other way.  A name in `jump` opens the page of that thing over this one, in the order of its table: among the selection of its kind from a section that shows the selected (`-`), among all of them from one that shows all (`=`).  The selection is not changed.  Under the first page is that of the subjects, with all there is to open; with nothing selected, the window starts there.",
  ~"The small map shows a whole ride, the part that the cursor's row is about bright; or a climb or a segment, with the roads you have ridden round it.  On a page that lists rides, the roads are those of the rides it shows: none with the list folded (`+`), the selected (`-`), or every ride's (`=`).  A green disc is the start, a red one the finish.  It stays, from page to page, until its key, or `q`, hides it; `Z` shows more round it, a step at a time, and `z` less again.  The map in the browser needs a server, started if there is none, which runs until `nch map --stop`.",
  ~"To select text with the mouse, hold Shift.",
] ## what the usage of `nch` says of it

proc keyTable*(g: Globals, room: Room): seq[Line] {.nimcall, raises: [].} =
  ## The keys of the window, as `?` shows them in a summary, those that the packages bring too (from the registry).
  var help = Help(here: {Here.low .. Here.high} - {hrSearch})
  for i in g.extensions.get(summaryInsetPoint):
    help.own.add (i.key, i.does & ": show it, hide it")
  for k in g.extensions.get(thingKeyPoint):
    help.own.add (k.key, k.does)
  help.own = help.own.deduplicate
  ruledRows(help.helpTable, room, indent = 2, alternate = false).lines.mapIt(it.line)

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
    order =
      sortingOf(s.pick.get.sorts.keys(g.extensions.get(valuePoint)), @[sort.get.key])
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
  let place = c.picking.sorts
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
    let sorts = subject[0].pick.get.sorts
    let order = sortingOf(sorts.keys(ext.get(valuePoint)), @[c.heading.key.get])
    doAssert order.isSome, "a heading sorts by a key of its things' subject"
    let shows = p.grid.rows.mapIt(it.id.get)
    let ids = shows.deduplicate
    var rowsOf: Table[int64, seq[int]] # (a thing may have several: a climb ridden twice)
    for r, thing in shows:
      rowsOf.mgetOrPut(thing, @[]).add r
    func rows(ordered: seq[int64]): seq[int] =
      for id in ordered:
        result.add rowsOf.must(id)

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
  ## The page of the subjects: of each that has a summary, a section named for it, its headline how many things it has
  ## and how many are selected (`subjects.selectedText`), then a table of them all as the subject lists them
  ## (`Picking.table`), which the window opens from their names and sorts by its headings.  Read in one transaction.
  st.reading:
    for s in g.summarised:
      let listed = s.pick.get.table(st)
      let selected = s.pick.get.selection(st).len
      let things = Things(subject: s.name, column: 0)
      let table = piece(listed.grid, some(things), listed.grid.sortsOf(listed.sortedBy))
      result.add Shown(
        name: s.name,
        pieces: @[
          headline(
            s.name, plain(count(listed.grid.rows.len)), note(s.selectedText(selected))
          ),
          ranked(st, g.extensions, table),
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
      context: kinds[0].context,
      draw: proc(t: Thing, behind: Behind, wider: float, columns, rows: int): Picture =
        try:
          st.reading:
            result = kinds.filterIt(it.subject == t.subject)[0].draw(
              st, t.id, behind, wider, columns, rows
            )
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
          pages.Around(insets: insetsOf(g, st, none(Thing))),
        )
      of skThings:
        (
          title(shown.picks[shown.at]),
          readSections(st, shown.chosen, shown.picks[shown.at].id),
          pages.Around(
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

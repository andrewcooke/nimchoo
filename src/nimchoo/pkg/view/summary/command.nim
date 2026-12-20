## `nch summary [SUBJECT] [--all] [--sort KEY... [--reverse]]`: the selected things of a subject (by default the activities), one at a time, in the window
## (`ui/pager`): a title (the thing as the subject says it: `subject.Pick`), then the sections the packages that know it
## contribute (`summary/sections`, laid out by `layout`).  The keys scroll the window, and `n` and `p` page through the
## selection in its order (`--all`: every thing, in the subject's own order; `--sort`, the order of the subject's keys,
## `subject.Picking.keys`).  Enter on a thing a table names (a climb
## in a ride's efforts: `window.Things`) shows its summary over this one (a stack, `Stacked`), as `nch summary climbs`
## would if its section shows the selected (`-`), as `nch summary climbs --all` if it shows all (`=`), sorted as its
## table is if that is by a key of the subject (`ranked`), and Esc goes back to where the window was.  Nothing changes
## the selection.  Printed (`nch --no-window`, or no terminal), every thing, one after another, as the window would show it
## were it as large as the thing.  The sections are in the order the packages are built, the more fundamental first
## (the ride, then its efforts).

import std/[algorithm, options, sequtils, sets, strutils, tables]
import ../../../core/[errors, extension, globals, line, markup, tabular]
import ../../library/args/[args, usage]
import ../../library/ui/[laidout, pager, window]
import ../../resource/db/store
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values, views]
import ../../registry/upkeep/upkeep
import ./[blocks, layout, params, sections]

{.push raises: [].}

const commandName* = "summary" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads
const defaultSubject* = "activities" ## the subject when none is given

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch summary`, described (for tab completion).
  summarySpec().argsDoc

const intro = @[
  ~"The selected things of a subject (by default the activities of the selection: see `nch activities --select`), one at a time, in the selection's order (with `--all`, every thing of the subject, in its own order; with `--sort`, in the order of the subject's keys, as its command sorts them): the thing on its first line, then its sections.  On a terminal, in a window with a cursor on a cell or a section's header, that the arrows move, the window following it; `k` and `j` move the window a line, `h` and `l` sideways, space, PgDn and PgUp a page, Home and End to the ends, the cursor kept in sight; space at the end of a thing, or `n`, the next thing, `p` the one before (Shift-Right and Shift-Left too), Shift-Home the first and Shift-End the last; Tab and Shift-Tab move the cursor from header to header, Enter on a header steps its section from folded (its headline only, marked `+`) to its selected rows (`-`, if its rows can be selected; where a section opens, or on all with `--all`) to all its rows (`=`) and back to folded, `=` shows the section the cursor is in a step more and `-` a step less (`+` and `_` every section), and a section stays as it was left from thing to thing; Enter on a heading that sorts (in the theme's `sort`), or on a cell under it, sorts its table by it, the better first, and again the other way (the heading in `sorted`; a ride's efforts by the climb's name, length, gain or gradient, a climb's by each place or the ride); Enter on a name that opens (in `jump`: a climb in a ride's efforts, a ride in a climb's) shows its summary over this one, among the selection of its kind if its section shows the selected (`-`: `nch summary climbs`), among all of them if it shows all (`=`: `nch summary climbs --all`), in the order of its table if that is sorted by a key of the kind (`--sort gain`, `--reverse`; by a place, in their own order), the row of the thing you came from in `source` with the cursor at its start (its section shown a step more if it did not show it), the selection unchanged, and Esc or Backspace goes back to where you were; `?` shows the keys, `q` (or Esc at the first summary) leaves the last page on the screen.  Elsewhere (`nch --no-window`, a pipe), every thing printed whole, one after another."
]

func sectionLines(sections: seq[SummarySection], room: Room): seq[Line] =
  ## The sections, as a table for the usage (from the registry), those of a subject together, in their order.
  if sections.len > 0:
    var table = grid(@["subject", "section", "what it shows"])
    for s in sections.sortedByIt(it.subject):
      table.rows.add row(@[plain(s.subject), plain(s.name), s.summary])
    result = tableLines(table, room)
    result.add ~""
    result.add (~"the subject is {defaultSubject} when none is given.").wrapped(room)

proc usageText*(g: Globals, room: Room): seq[Line] =
  ## The usage: the introduction, the options and the sections, wrapped to the room.
  usageOf(
    commandName,
    headOptions,
    summarySpec().argsDoc,
    room,
    intro,
    sections =
      @[("sections", sectionLines(g.extensions.get(summarySectionPoint), room))],
  )

type Chosen* = object
  ## the subject, its things and their order, and its sections in order
  subject*: Subject
  picking*: Picking
  order*: Option[Sorting] ## none: the things' own
  sections*: seq[SummarySection]
  extensions*: Extensions
    ## what the packages contributed (a section may read a point of its own)

proc choose*(
    g: Globals, asked: Option[string], sortWords: seq[string] = @[], reverse = false
): Parsed[Chosen] =
  ## The subject the command line asks for, its sections, and the order of its keys `sortWords` (`reverse`: the other
  ## way round), by name, or what is wrong (the registry says what exists).
  let subject =
    chooseSubject(g.extensions.get(subjectPoint), asked, "a summary", defaultSubject)
  if subject.kind != pkOk:
    return problemWith[Chosen](subject.why)
  let s = subject.params
  let mine = g.extensions.get(summarySectionPoint).filterIt(it.subject == s.name)
  if mine.len == 0 or s.pick.isNone:
    return problemWith[Chosen](~"there is no summary of {s.name}")
  var order = none(Sorting)
  if sortWords.len > 0:
    let keys = s.pick.get.keys(g.extensions.get(valuePoint))
    order = sortingOf(keys, sortWords)
    if order.isNone:
      return problemWith[Chosen](sortProblem(keys, sortWords))
    if reverse:
      order = some(order.get.reversed)
  parsedOk(
    Chosen(
      subject: s,
      picking: s.pick.get,
      order: order,
      sections: mine,
      extensions: g.extensions,
    )
  )

proc pagesOf(st: Session, c: Chosen, among: Among): seq[Pick] {.raises: [StoreError].} =
  ## The things a summary pages through, in the order: the selection, all, or those listed (in the order of all).
  case among.kind
  of amSelection:
    c.picking.selection(st, c.order)
  of amAll:
    c.picking.all(st, c.order)
  of amListed:
    let listed = among.ids.toHashSet
    c.picking.all(st, c.order).filterIt(it.id in listed)

func amongOf(all: bool): Among =
  ## The selection, or `all`.
  Among(kind: (if all: amAll else: amSelection))

func title*(p: Pick): Line =
  ## The first line of a thing's text: the thing as the subject says it.
  ~"<em {p.label}>"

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
    let picking = subject[0].pick.get
    let order = sortingOf(picking.keys(ext.get(valuePoint)), @[c.heading.key.get])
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
        better: rows(picking.rank(st, ids, order.get)),
        worse: rows(picking.rank(st, ids, order.get.reversed)),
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

type Stacked = object
  ## a summary on the stack: a subject's things (its selection, or all), which one is shown, and where the window was
  ## on it (to come back to)
  chosen: Chosen
  among: Among
  picks: seq[Pick]
  at: int
  view: Option[View]
  source: Option[Thing]
    ## the thing it was opened from, whose rows are marked (`layout.document`); none: the first

func named(s: Stacked): string =
  ## The summary as it would be typed after `nch summary`: "climbs --all --sort gain".
  result = s.chosen.subject.name
  case s.among.kind
  of amSelection:
    discard
  of amAll:
    result.add " --all"
  of amListed:
    result.add " " & s.among.said
  let order = s.chosen.order
  if order.isSome:
    result.add " --sort " & order.get.mapIt($it).join(" ")
    if order.get[0].reversed:
      result.add " --reverse"

proc browse(
    g: Globals, st: Session, first: Stacked, w: var Opened
) {.raises: [StoreError].} =
  ## The things one at a time in the window, `n` and `p` moving through them, until `q`.  Enter on a thing's name
  ## opens its summary over this one, among the selection, all, or those it lists (`Opening.among`: a tag's rides); Esc goes back.  A section's state is
  ## kept from thing to thing of a summary.
  var stack = @[first]
  var folds = initTable[string, Choices]()
    # (by summary: two subjects may each have a section "efforts", and a subject's selection and all open differently)
  while true:
    let shown = stack[^1]
    let name = shown.named
    let drawn = readSections(st, shown.chosen, shown.picks[shown.at].id)
    let t = title(shown.picks[shown.at])
    let laid = proc(room: Room, folds: Choices): Laid =
      document(t, drawn, room, folds, shown.source)
    let around = window.Around(
      path: (if stack.len > 1: stack.mapIt(it.named) else: @[]),
      place: some((shown.at, shown.picks.len)),
    )
    var kept = folds.getOrDefault(name, Choices(all: shown.among.kind == amAll))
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
    of mvEnter:
      stack[^1].view = some(left.view) # (to come back to, or to stay at)
      let o = left.opening.get
      let opened =
        if o.sort.isSome:
          choose(g, some(o.thing.subject), @[o.sort.get.key], o.sort.get.reversed)
        else:
          choose(g, some(o.thing.subject))
      if opened.kind == pkOk:
        # (otherwise the subject has no summary: Enter does nothing)
        let c = opened.params
        var picks: seq[Pick]
        st.reading:
          picks = pagesOf(st, c, o.among)
        let at = picks.mapIt(it.id).find(o.thing.id)
        if at >= 0:
          # (otherwise it is retired: shown, but in neither list)
          let source =
            Thing(subject: shown.chosen.subject.name, id: shown.picks[shown.at].id)
          stack.add Stacked(
            chosen: c, among: o.among, picks: picks, at: at, source: some(source)
          )
    else:
      return

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch summary ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g, g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch summary", usageText(g, g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch summary", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  let chosen = choose(g, p.subject, p.sortWords, p.reverse)
  if chosen.kind != pkOk:
    return usageError(g, "nch summary", usageText(g, g.room(osErr)), chosen.problem)
  let c = chosen.params
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, "nch summary", e.msg)
  try:
    let stop = stopIfEmpty(g, st, c.subject, not p.all)
    if stop.isSome:
      return stop.get
    # (what the sections read, brought up to date first: then they only read)
    var needs: seq[string]
    for s in g.extensions.get(summarySectionPoint):
      needs.add s.needs # (every subject's: a summary may open another's)
    let said = upkept(g, st, commandName, needs)
    var picks: seq[Pick]
    st.reading:
      picks = pagesOf(st, c, amongOf(p.all))
    if picks.len == 0:
      g.warn(~"there are no {c.subject.name}") # (nothing to show is no failure)
      return exitOk
    var w = openWindow(g)
    if w.isNone:
      g.showAll(osOut, printedLines(st, c, picks, g.room(osOut)))
    else:
      try:
        browse(g, st, Stacked(chosen: c, among: amongOf(p.all), picks: picks), w.get)
      finally:
        closeWindow(g, w.get, none(Line))
    for l in said:
      g.warn(l)
    exitOk
  except StoreError as e:
    failure(g, "nch summary", e.msg)
  finally:
    st.close()

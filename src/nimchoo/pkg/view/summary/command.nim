## `nch summary [SUBJECT]`: the selected things of a subject (by default the activities), one at a time, in the window
## (`ui/pager`): a title (the thing as the subject says it: `subject.Pick`), then the sections the packages that know it
## contribute (`summary/sections`, laid out by `layout`).  The keys scroll the window, and `n` and `p` page through the
## selection in its order.  Enter on a thing a table names (a climb in a ride's efforts: `window.Things`) shows its
## summary over this one (a stack, `Stacked`), `n` and `p` paging through the things of that table as it was shown
## (a summary always pages through a list of things: the selection, or a table's rows), and Esc goes back to where the
## window was.  Printed (`nch --no-window`, or no terminal), every thing, one after another, as the window would show it
## were it as large as the thing.  The sections are in the order the packages are built, the more fundamental first
## (the ride, then its efforts).

import std/[algorithm, options, sequtils, strformat, tables]
import ../../../core/[errors, extension, globals, line, markup, tabular]
import ../../library/args/[args, usage]
import ../../library/ui/[pager, window]
import ../../resource/db/store
import ../../spine/user/session
import ../../registry/subject/[subjects, views]
import ../../registry/upkeep/upkeep
import ./[layout, params, sections]

{.push raises: [].}

const commandName* = "summary" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads
const defaultSubject* = "activities" ## the subject when none is given

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch summary`, described (for tab completion).
  summarySpec().argsDoc

const intro = @[
  ~"The selected things of a subject (by default the activities of the selection: see `nch activities --select`), one at a time, in the selection's order: the thing on its first line, then its sections.  On a terminal, in a window with a cursor on a cell or a section's header, that the arrows move, the window following it; `k` and `j` move the window a line, `h` and `l` sideways, space, PgDn and PgUp a page, Home and End to the ends, the cursor kept in sight; space at the end of a thing, or `n`, the next thing, `p` the one before (Shift-Right and Shift-Left too), Shift-Home the first and Shift-End the last; Tab and Shift-Tab move the cursor from header to header, Enter on a header steps its section from folded (its headline only, marked `+`) to its selected rows (`o`, if only some are selected) to all its rows (`-`) and back to folded, `-` folds all and `+` opens all, and a section stays as it was left from thing to thing; Enter on a name underlined (a climb in a ride's efforts, a ride in a climb's) shows its summary over this one, `n` and `p` then going through the things of that table as it was shown, and Esc or Backspace goes back to where you were; `?` shows the keys, `q` (or Esc at the first summary) leaves the last page on the screen.  Elsewhere (`nch --no-window`, a pipe), every thing printed whole, one after another."
]

func sectionLines(sections: seq[SummarySection], room: Room): seq[Line] =
  ## The sections, as a table for the usage (from the registry), those of a subject together, in their order.
  if sections.len > 0:
    var table = @[headingsLine(@["subject", "section", "what it shows"])]
    for s in sections.sortedByIt(it.subject):
      table.add rowLine(@[plain(s.subject), plain(s.name), s.summary])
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
  ## the subject, the things of its selection, and its sections in order
  subject*: Subject
  picking*: Picking
  sections*: seq[SummarySection]
  extensions*: Extensions
    ## what the packages contributed (a section may read a point of its own)

proc choose*(g: Globals, asked: Option[string]): Parsed[Chosen] =
  ## The subject the command line asks for and its sections, by name, or what is wrong (the registry says what exists).
  let subject =
    chooseSubject(g.extensions.get(subjectPoint), asked, "a summary", defaultSubject)
  if subject.kind != pkOk:
    return problemWith[Chosen](subject.why)
  let s = subject.params
  let mine = g.extensions.get(summarySectionPoint).filterIt(it.subject == s.name)
  if mine.len == 0 or s.pick.isNone:
    return problemWith[Chosen](~"there is no summary of {s.name}")
  parsedOk(
    Chosen(subject: s, picking: s.pick.get, sections: mine, extensions: g.extensions)
  )

func title*(p: Pick): Line =
  ## The first line of a thing's text: the thing as the subject says it.
  ~"<em {p.label}>"

proc readSections(
    st: Session, c: Chosen, id: int64
): seq[Shown] {.raises: [StoreError].} =
  ## What each section has to show of the thing `id` (those with nothing left out), read in one transaction.
  st.reading:
    for s in c.sections:
      let pieces = s.read(st, c.extensions, id)
      if pieces.len > 0:
        result.add Shown(name: s.name, pieces: pieces)

proc printedLines*(
    st: Session, c: Chosen, picks: seq[Pick], room: Room
): seq[Line] {.raises: [StoreError].} =
  ## Every thing, one after another (a blank line between), as it is printed.
  for i, p in picks:
    if i > 0:
      result.add ~""
    let sections = readSections(st, c, p.id)
    let all = Folds(chosen: sections.mapIt((it.name, fdAll)).toTable) # (every row)
    result.add document(title(p), sections, room.boundless, all).whole

type Stacked = object
  ## a summary on the stack: a subject's things (its selection, or those of a table it was opened from), which one is
  ## shown, and where the window was on it (to come back to)
  chosen: Chosen
  picks: seq[Pick]
  at: int
  view: Option[View]

proc browse(
    g: Globals, st: Session, first: Stacked, w: var Opened
) {.raises: [StoreError].} =
  ## The things one at a time in the window, `n` and `p` moving through them, until `q`.  Enter on a thing's name
  ## opens its summary over this one, paging through the things of the table it was in, as shown; Esc goes back.  A
  ## section's state is kept from thing to thing of a subject.
  var stack = @[first]
  var folds = initTable[string, Folds]()
    # (by subject: two may each have a section "efforts")
  while true:
    let shown = stack[^1]
    let name = shown.chosen.subject.name
    let drawn = readSections(st, shown.chosen, shown.picks[shown.at].id)
    let t = title(shown.picks[shown.at])
    let laid = proc(room: Room, folds: Folds): Laid =
      document(t, drawn, room, folds)
    let around = Around(
      path: (if stack.len > 1: stack.mapIt(it.chosen.subject.name) else: @[]),
      place: some((shown.at, shown.picks.len)),
    )
    var kept = folds.getOrDefault(name)
    let left = w.browse(laid, around, kept, shown.view)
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
      stack[^1].view = some(left.view)
      let o = left.opening.get
      let opened = choose(g, some(o.things[o.at].subject))
      if opened.kind == pkOk:
        # (otherwise the subject has no summary: Enter does nothing)
        var picks: seq[Pick]
        st.reading:
          picks = opened.params.picking.these(st, o.things.mapIt(it.id))
        stack.add Stacked(chosen: opened.params, picks: picks, at: o.at)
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
  let chosen = choose(g, p.subject)
  if chosen.kind != pkOk:
    return usageError(g, "nch summary", usageText(g, g.room(osErr)), chosen.problem)
  let c = chosen.params
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, "nch summary", e.msg)
  try:
    let stop = stopIfEmpty(g, st, c.subject, true)
    if stop.isSome:
      return stop.get
    # (what the sections read, brought up to date first: then they only read)
    var needs: seq[string]
    for s in g.extensions.get(summarySectionPoint):
      needs.add s.needs # (every subject's: a summary may open another's)
    let said = upkept(g, st, commandName, needs)
    var picks: seq[Pick]
    st.reading:
      picks = c.picking.selection(st)
    var w = openWindow(g)
    if w.isNone:
      g.showAll(osOut, printedLines(st, c, picks, g.room(osOut)))
    else:
      try:
        browse(g, st, Stacked(chosen: c, picks: picks), w.get)
      finally:
        closeWindow(g, w.get, none(Line))
    for l in said:
      g.warn(l)
    exitOk
  except StoreError as e:
    failure(g, "nch summary", e.msg)
  finally:
    st.close()

## `nch summary [SUBJECT]`: the selected things of a subject (by default the activities), one at a time, in the terminal: a
## title (the thing as the subject says it: `subject.Pick`), then the sections the packages that know it contribute
## (`summary/sections`), what fits the window of each, the most important first (`layout`).  The keys move through the selection
## in its order: right, space or Enter the next, left the one before, `q` quits; the page is laid out again when the
## window is resized.  With `--full`, or when the output is not a terminal, every section in full for every thing, printed
## one after another.  The sections are in the order the packages are built, the more fundamental first (the ride, then its efforts).

import std/[options, sequtils, strformat, terminal]
import ../../../core/[errors, extension, globals, keys, line, markup, ruled]
import ../../library/args/[args, usage]
import ../../library/ui/screen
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
  ~"The selected things of a subject (by default the activities of the selection: see `nch activities --select`), one at a time, in the selection's order: the thing on its first line, then its sections, each in as much detail as the window has room for (those with no room are named on the last line, in red).  Right, space or Enter: the next; left: the one before; `q`: quit."
]

func sectionLines(sections: seq[SummarySection], room: Room): seq[Line] =
  ## The sections, as a table for the usage (from the registry).
  var rows: seq[seq[Line]]
  for s in sections:
    rows.add @[plain(s.subject), plain(s.name), plain(s.summary)]
  if rows.len > 0:
    result = ruled(@["subject", "section", "what it shows"], rows, room)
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

type
  Chosen* = object
    ## the subject, the things of its selection, and its sections in order
    subject*: Subject
    pick*: PickList
    sections*: seq[SummarySection]
    extensions*: Extensions
      ## what the packages contributed (a section may read a point of its own)

  StepKind* = enum
    stGo ## show the thing at `to`
    stQuit

  Step* = object ## what a key does
    case kind*: StepKind
    of stGo:
      to*: int
    of stQuit:
      discard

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
    Chosen(subject: s, pick: s.pick.get, sections: mine, extensions: g.extensions)
  )

func stepOf*(k: Key, at, count: int): Step =
  ## Where a key goes from the thing at `at` of `count`: right, space or Enter the next, left the one before (it stops at
  ## the ends); `q`, Ctrl-C, Ctrl-D and the end of the input quit; anything else (a resized window) stays, to be drawn again.
  case k.kind
  of kkRight:
    Step(kind: stGo, to: min(at + 1, count - 1))
  of kkLeft:
    Step(kind: stGo, to: max(at - 1, 0))
  of kkChar:
    case k.c
    of ' ', '\r', '\n':
      Step(kind: stGo, to: min(at + 1, count - 1))
    of 'q', 'Q', '\x03', '\x04':
      Step(kind: stQuit)
    else:
      Step(kind: stGo, to: at)
  of kkEnded:
    Step(kind: stQuit)
  of kkUp, kkDown, kkPageUp, kkPageDown, kkHome, kkEnd, kkBackTab, kkOther,
      kkInterrupted:
    Step(kind: stGo, to: at)

func title*(p: Pick, at, count: int): Line =
  ## The first line of a page: the thing as the subject says it, and where it is in the selection.
  ~"<em {p.label}><fill><hide {at + 1}/{count}>"

proc readSections(
    st: Session, c: Chosen, id: int64
): seq[(string, seq[Form])] {.raises: [StoreError].} =
  ## The forms of what each section has to show of the thing `id` (those with nothing left out), read in one
  ## transaction.
  st.reading:
    for s in c.sections:
      let forms = s.read(st, c.extensions, id)
      if forms.len > 0:
        result.add (s.name, forms)

proc shownAt(drawn: seq[(string, seq[Form])], room: Room): seq[Shown] =
  ## Each section in the form that fits the room (`layout.chosen`).
  for (name, forms) in drawn:
    result.add Shown(name: name, pieces: chosen(forms, room))

proc fullLines*(
    st: Session, c: Chosen, picks: seq[Pick], room: Room
): seq[Line] {.raises: [StoreError].} =
  ## Every thing, every section in full, one after another (a blank line between), its tables wrapped to the room.
  for i, p in picks:
    if i > 0:
      result.add ~""
    let drawn = readSections(st, c, p.id)
    result.add full(title(p, i, picks.len), drawn.shownAt(room), room)

proc browse(
    g: Globals, st: Session, c: Chosen, picks: seq[Pick]
) {.raises: [StoreError].} =
  ## The things one at a time, the keys moving through them, until `q`.  (The input is raw meanwhile.)
  let paint = g.paintOf(osOut)
  let marked = g.room(osOut).marked
  let resizing = startScreen()
  var shown = 0 # (how many lines the last page has: the prompt goes below them)
  defer:
    endScreen(resizing, shown + 1)
  var at = 0
  var read = -1
  var drawn: seq[(string, seq[Form])]
  while true:
    if read != at:
      drawn = readSections(st, c, picks[at].id)
      read = at
    let (width, height) = windowSize()
    let room = Room(columns: width, marked: marked)
    let lines =
      page(title(picks[at], at, picks.len), drawn.shownAt(room), room, height - 1)
    drawPage(lines, paint)
    shown = lines.len
    let step = stepOf(nextKey(), at, picks.len)
    case step.kind
    of stQuit:
      return
    of stGo:
      at = step.to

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
    for s in c.sections:
      needs.add s.needs
    let said = upkept(g, st, commandName, needs)
    var picks: seq[Pick]
    st.reading:
      picks = c.pick(st)
    let saved =
      if p.full or not g.terminal[osOut] or not isatty(stdin):
        none(Saved)
      else:
        rawInput()
    if saved.isNone:
      g.showAll(osOut, fullLines(st, c, picks, g.room(osOut)))
    else:
      try:
        browse(g, st, c, picks)
      finally:
        restoreInput(saved.get)
    for l in said:
      g.warn(l)
    exitOk
  except StoreError as e:
    failure(g, "nch summary", e.msg)
  finally:
    st.close()

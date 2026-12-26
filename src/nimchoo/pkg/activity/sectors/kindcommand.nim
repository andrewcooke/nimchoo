## What every kind's command does (`nch climbs`), made from what the kind has of its own (`params.SectorCommand`).
## With no arguments the kind's selection, with the time of each and where it ranks; criteria (`found.nim`) or `--all`
## search every one, and `--select` keeps what they find as the selection (as `nch activities` does); an `ACTION`
## (`--retire`, `--rename`, the kind's own) acts on what the search finds.  The
## kind's tasks (`upkeep/tasks`) are asked for before a list reads.  The sectors are shared by all users.

import std/[options, sequtils, strformat, strutils, tables, times]
import ../../../core/[errors, extension, globals, line, logfile, manifest, unitfix]
import ../../library/args/[args, usage]
import ../../library/groups/groups
import ../../library/near/near
import ../../library/ui/[laidout, pager, style, units, vocabulary]
import ../../resource/db/[sqltext, statement, store]
import ../../spine/user/session
import ../../registry/subject/[sort, steps, values]
import ../../registry/upkeep/[step, upkeep]
import ./[byname, chosen, display, edit, found, keep, kinds, listing, params, shown]

{.push raises: [].}

proc valuesIn[E](c: SectorCommand[E], g: Globals): seq[Value] =
  ## The kind's values, of those the packages offer.
  c.valuesOf(g.extensions.get(valuePoint))

proc argsOf*[E](c: SectorCommand[E], g: Globals): ArgsDoc =
  ## The arguments of the kind's command, described (for tab completion).
  c.sectorSpec(c.valuesIn(g)).argsDoc

func intro[E](c: SectorCommand[E]): seq[Line] =
  ## The introduction: the steps of a search (`subject/steps`, with the place-name steps of `near`), and where the
  ## sectors come from.
  let (things, w) = (c.kind.name, c.words)
  let filters = @[
    Step(key: "filters", line: ~"apply the filters (criteria), combined with \"and\".")
  ]
  @[
    ~"show the {w.selection} (with criteria, or `--all`, the {things} they find among all of them; `--select` keeps those as the selection; an import selects the {things} of what it imported).",
    ~"with criteria (or `--all`), the {things} listed are found in these steps:",
  ] &
    stepLines(
      @[
        Step(
          line: ~"start with all the {things} that are not retired (with `--retired`, those that are)."
        ),
        withinStep(w),
        Step(line: placesStep()),
        Step(line: eachPlaceStep(things, leave(filters)), inner: filters),
        Step(
          line: ~"if `--invert`, use instead the {things} of step #within# that step #filters# left out."
        ),
        alsoStep(w),
        selectStep(w),
        displayStep(w),
      ],
      @[
        skippedLine(w) &
          ~"  `--all` is the criterion that keeps everything: it runs the steps above.",
        c.about,
      ],
    )

func notes[E](c: SectorCommand[E]): seq[Line] =
  @[
    ~"The {c.kind.name} are shared by all users (`--user` says whose selection is used, and whose attempts are \"yours\").",
    windowNote,
  ]

proc usageText*[E](c: SectorCommand[E], room: Room, values: seq[Value]): seq[Line] =
  ## The usage: the synopsis, the introduction, the options and the notes, wrapped to the room.
  usageOf(
    c.kind.name, hoDbAndUser, c.sectorSpec(values).argsDoc, room, c.intro, c.notes
  )

func retiredText(k: SectorKind, n: int): string =
  ## Said when a list leaves out the retired ones.
  count(n) & (if n == 1: &" {k.one} is retired" else: &" {k.name} are retired") &
    &" (hidden; `nch {k.name} --retired` shows them): the numbers in the names include them"

proc foundIn*[E](
    st: Session,
    c: SectorCommand[E],
    criteria: Criteria[E],
    among = amEvery,
    also = false,
    order: Sorting = c.defaultOrder,
): Found {.raises: [StoreError].} =
  ## Those of the kind that the criteria find, in the order (`found.foundOf`, with the kind's own conditions).
  foundOf(st, c.kind, criteria.sector, order, c.conditions(st, criteria), among, also)

proc renameOne(
    g: Globals, st: Session, k: SectorKind, id: int64, name: string
): int {.raises: [StoreError].} =
  ## `--rename NEW`, of the one found.
  let was = shownName(st, id)
  rename(st, id, name)
  g.keepSector(st, k, id, "--rename", @[name])
  let said = ~"{was} is now called {shownName(st, id)}"
  g.log.log(lvInfo, k.name, leSaved, said.plainText)
  g.done(said)
  exitOk

proc nameAgain(
    g: Globals, st: Session, k: SectorKind, nameOne: NameOne, ids: seq[int64]
): int {.raises: [StoreError].} =
  ## `--auto`: forget the names of the sectors `ids`, and name each again.
  for id in ids:
    let was = shownName(st, id)
    setAuto(st, id)
    g.forgetSector(st, k, id, "--rename")
    # (what it could not do, the naming has said: the next list names it)
    let said =
      if nameOne(g, st, id):
        ~"{was} is now called {shownName(st, id)}"
      else:
        ~"{was}: the name is forgotten"
    g.log.log(lvInfo, k.name, leSaved, said.plainText)
    g.done(said)
  exitOk

proc retire(
    g: Globals, st: Session, k: SectorKind, ids: seq[int64], retiring: bool
): int {.raises: [StoreError].} =
  ## `--retire` (or with `retiring` false, `--unretire`) the sectors `ids`.
  let changing = st.db.query(
    int64,
    "select id from sector where id in (select value from json_each(:ids)) and retired = :was",
    ids = jsonList(ids),
    was = ord(not retiring),
  )
  st.writing:
    for id in changing:
      setRetired(st, id, retiring)
  for id in ids:
    if retiring:
      g.keepSector(st, k, id, "--retire")
    else:
      g.forgetSector(st, k, id, "--retire")
  let n = counted(changing.len, k.one, k.name)
  let said =
    if changing.len == 0:
      ~"nothing to do: {counted(ids.len, k.one, k.name)} found, none to change"
    elif retiring:
      ~"retired {n}: hidden from the searches (`nch {k.name} --retired` finds them; `--unretire` shows them again)"
    else:
      ~"{n} shown again"
  if changing.len > 0:
    g.log.log(lvInfo, k.name, leSaved, said.plainText)
  g.done(said)
  exitOk

proc actOn[E](
    g: Globals, st: Session, c: SectorCommand[E], act: Act, scope: Listing[E]
): int {.raises: [StoreError].} =
  ## `ACTION`: what is done to those the search finds (the selection, with no criteria).
  let ids =
    case scope.search.kind
    of seSelection:
      chosenOf(st, c.kind)
    of seAll, seFound:
      let found = foundIn(st, c, scope.criteria, scope.search.searchedAmong)
      g.notThere found.missing
      found.ids
  case act.kind
  of akOwn:
    act.own.run(g, st, ids)
  of akRename:
    if ids.len == 0:
      g.done(~"nothing to do: no {c.kind.one} is found")
      return exitOk
    let texts = scope.criteria.sector.names
    let one = theOne(
      st,
      ids,
      if texts.len == 1:
        texts[0]
      else:
        "",
    )
    if one.isNone:
      let names = shownNames(st)
      raiseStore(
        fmt"`--rename` names one {c.kind.one}, and {ids.len} are found: " &
          ids.mapIt(names.getOrDefault(it, notYetNamed)).join(", ")
      )
    renameOne(g, st, c.kind, one.get, act.newName)
  of akAuto:
    if ids.len == 0:
      g.done(~"nothing to do: no {c.kind.one} is found")
      return exitOk
    nameAgain(g, st, c.kind, c.nameOne, ids)
  of akRetire:
    retire(g, st, c.kind, ids, retiring = true)
  of akUnretire:
    retire(g, st, c.kind, ids, retiring = false)

proc listed[E](
    g: Globals, st: Session, c: SectorCommand[E], list: Listing[E], values: seq[Value]
): int {.raises: [StoreError, DownloadError].} =
  ## The list: the selection, or what the search finds, with each one's times and ranks.
  let k = c.kind
  # (what the list reads, brought up to date first: the kind's own of the rides not looked at, and the names of those
  # that have none)
  var read = k.tables & @["effort"]
  for v in values:
    read.add v.tables
  let kept = bringUpToDate(g, st, k.name, shAll, tasksReading(g, read))
  g.sayAdvisories(k.name, kept.advisories)
  if not kept.ok:
    return exitFailure
  var ids: seq[int64]
  var groups: seq[int] # (each row's group; none: each row its own)
  var used: seq[string] # (the values used to filter or sort: each is seen)
  for r in list.criteria.sector.ranges:
    used.add r.value.name
  used.add c.used(list.criteria.own)
  case list.search.kind
  of seSelection:
    # (the selection, in its own order or the one given: kept with it if asked)
    if list.order.isSome:
      used.add list.order.get.mapIt(it.key.name)
    ids = chosenOf(st, k, list.order)
    if list.search.select and list.order.isSome:
      st.replaceSelection(k, ids)
    if ids.len == 0:
      g.tell(
        osOut,
        ~"no {k.name} are selected: `nch {k.name} CRITERIA --select` chooses {k.name} (`nch {k.name} --ridden --select`: those of the selected activities), `nch {k.name} --all` lists every {k.one}",
      )
      return exitOk
  of seAll, seFound:
    let order = list.order.get(c.defaultOrder)
    used.add order.mapIt(it.key.name)
    let found = foundIn(
      st, c, list.criteria, list.search.searchedAmong, list.search.addsSelection, order
    )
    for note in found.notes:
      g.show(osErr, plain(note))
    ids = found.ids
    if list.order.isNone:
      let grouped = c.grouped(st, list.criteria.own, ids)
      if grouped.isSome:
        ids = grouped.get.concat
        groups = groupNumbers(ids, grouped.get)
    if list.search.select:
      st.replaceSelection(k, ids)
      g.log.log(lvInfo, k.name, leSaved, counted(ids.len, k.one, k.name))
    if list.search.kind == seAll:
      # (--all: every one, and how many are hidden)
      let hidden = countRetired(st, k)
      if hidden > 0:
        g.warn retiredText(k, hidden)
    if ids.len == 0:
      let what =
        if list.search.select:
          &" (the {k.name} selection is now empty)"
        else:
          ""
      g.show(osOut, ~"no {k.one} meets the criteria{what}")
      return exitOk
  let columns = columnsOf(values, used)
  let extra = columns.filterIt(not it.shown) # (the description has the others)
  let rows = summaries(st, k, ids, extra)
  let natural =
    summaryLines(k, rows, local(), g.room(osOut).boundless, getTime(), extra, groups)
  # (the last line, as the activities': the count in the selection's style when those listed are the selection)
  let last = doneLine(
    listDone(
      ids.len,
      some(countLive(st, k)),
      k.one,
      k.name,
      list.search.isSelection,
      totalsText(st, k, columns, ids),
    )
  )
  showText(
    g,
    proc(room: Room): Laid =
      tableOf(natural, room),
    some(last),
  )
  exitOk

proc runOf*[E](
    c: SectorCommand[E], g: Globals, args: seq[string], again: CommandProc
): int {.raises: [].} =
  ## The kind's command with these arguments (`again`: the kind's `run`, to run again with a unit filled in); returns the
  ## exit status.
  let values = c.valuesIn(g)
  let parsed = c.parseArgs(args, values)
  let command = "nch " & c.kind.name
  case parsed.kind
  of pkHelp:
    g.showAll osOut, c.usageText(g.room(osOut), values)
    return exitOk
  of pkProblem:
    return usageError(g, command, c.usageText(g.room(osErr), values), parsed.why)
  of pkUnit:
    return unitRetry(g, command, parsed.fix, again)
  of pkOk:
    discard
  let p = parsed.params
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, command, e.msg)
  try:
    case p.action
    of saAct:
      actOn(g, st, c, p.act, p.scope)
    of saDeleteAll:
      c.deleteAll.get.run(g, st, parsed.yOrN)
    of saList:
      listed(g, st, c, p.list, values)
  except StoreError, DownloadError:
    failure(g, command, getCurrentExceptionMsg())

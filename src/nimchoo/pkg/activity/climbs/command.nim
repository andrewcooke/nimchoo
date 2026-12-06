## `nch climbs`: the climbs.  With no arguments the climbs selection, with the time of each and where it ranks; criteria
## (`found.nim`) or `--all` search every climb, and `--select` keeps what they find as the selection (as `nch activities`
## does); `--edit NAME` changes one (its name, or whether it is hidden); `--retired` and `--duplicates` are lists for tidying.  The climbs of the activities that have not been looked at are worked out by an
## import (`imported.nim`) and, for any still lacking, by this command, and kept (see work.nim).  The climbs are shared by all users.

import std/[algorithm, options, sequtils, strformat, times]
import ../../../core/[ask, errors, extension, globals, line, logfile]
import ../../library/args/[args, usage]
import ../../library/near/near
import ../../library/ui/[live, style, units, vocabulary]
import ../../resource/db/store
import ../../spine/user/session
import ../../registry/subject/[sort, steps, values]
import ../altitude/ensure
import ../segments/edit
import
  ./[attempts, byname, chosen, duplicates, found, naming, params, report, sorting, work]

{.push raises: [].}

const commandName* = "climbs" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch climbs`, described (for tab completion).
  climbSpec(climbValues(g.extensions.get(valuePoint))).argsDoc

func intro(): seq[Line] =
  ## The introduction: the steps of a search (`subject/steps`, with the place-name steps of `near`), and where climbs come
  ## from.
  let filters = @[
    Step(key: "filters", line: ~"apply the filters (criteria), combined with \"and\".")
  ]
  @[
    ~"show the climbs selection (with criteria, or `--all`, the climbs they find among all of them; `--select` keeps those as the selection; an import selects the climbs of what it imported).",
    ~"with criteria (or `--all`), the climbs listed are found in these steps:",
  ] &
    stepLines(
      @[
        Step(line: ~"start with all the climbs (those not retired)."),
        withinStep(words),
        Step(line: placesStep()),
        Step(line: eachPlaceStep("climbs", leave(filters)), inner: filters),
        Step(
          line: ~"if `--invert`, use instead the climbs of step #within# that step #filters# left out."
        ),
        alsoStep(words),
        selectStep(words),
        displayStep(words),
      ],
      @[
        skippedLine(words) &
          ~"  `--all` is the criterion that keeps everything: it runs the steps above.",
        ~"the climbs are found in each ride's altitude (the device's and a terrain model's blended: see `nch packages altitude`), once: an import works out those of every activity that has not been looked at (about a minute for two thousand rides), and keeps them; this command works out any that are still lacking.  a ride that goes over part of a climb but not all of it makes a climb of its own.",
      ],
    )

const notes = ~~"""
  The climbs are shared by all users (`--user` says whose selection is used, and whose attempts are "yours").
  """

proc usageText*(room: Room, values: seq[Value]): seq[Line] =
  ## The usage: the synopsis, the introduction, the options and the notes, wrapped to the room.
  usageOf(commandName, headOptions, climbSpec(values).argsDoc, room, intro(), notes)

func retiredText(n: int): string =
  ## Said when a list leaves out the retired climbs.
  count(n) & (if n == 1: " climb is retired" else: " climbs are retired") &
    " (hidden; `nch climbs --retired` shows them): the numbers in the names include them"

proc editClimb(g: Globals, st: Store, e: Edit): int {.raises: [StoreError].} =
  ## `--edit NAME` with one thing to change.
  let id = findShown(st, e.climb)
  let was = shownName(st, id)
  var said: Line
  case e.change.kind
  of ckRetire, ckUnretire:
    let retiring = e.change.kind == ckRetire
    setRetired(st, id, retiring)
    said =
      if retiring:
        ~"{was} is retired: hidden from the lists (`nch climbs --retired` shows it; `--unretire` brings it back)"
      else:
        ~"{was} is shown again"
  of ckAuto:
    setAuto(st, id)
    try:
      let named = nameClimbs(
        g,
        st,
        commandName,
        proc(line: Line) {.closure, raises: [].} =
          g.show(osErr, line),
        only = some(id),
      )
      # (what it could not do, nameClimbs has said)
      said =
        if named.named == 1:
          ~"{was} is now called {shownName(st, id)}"
        elif named.nothing == 1:
          ~"{was}: the name is forgotten; no place is near it (it is shown as {shownName(st, id)})"
        else:
          ~"{was}: the name is forgotten"
    except DownloadError as e:
      said = ~"{was}: the name is forgotten; {e.msg} (the next `nch climbs` names it)"
  of ckRename:
    rename(st, id, e.change.newName)
    said = ~"{was} is now called {shownName(st, id)}"
  g.log.log(lvInfo, commandName, leSaved, said.plainText)
  g.show(osOut, said)
  exitOk

proc deleteClimbs(g: Globals, st: Store, yOrN: YesOrNo): int {.raises: [StoreError].} =
  ## `--all --delete`: every climb and the efforts on them go; the next `nch climbs` works them out again.
  let what = describe(countClimbs(st))
  let refused = askDelete(g, what, yOrN)
  if refused.isSome:
    return refused.get
  clearClimbs(st)
  st.reclaim()
  g.log.log(lvInfo, commandName, leDeleted, fmt"deleted {what} from {st.path}")
  sayDeleted(g, fmt"deleted {what}")
  exitOk

proc workOut(g: Globals, st: Session): Worked {.raises: [StoreError, DownloadError].} =
  ## The heights of the ground the rides lack (`altitude`), then the climbs of the rides not looked at, each followed by
  ## its line on a terminal (which stays on the screen at the end, as the import's do); a warning for the rides that wait
  ## for a tile.
  let say = proc(line: Line) {.closure, raises: [].} =
    g.show(osErr, line)
  let live =
    if canLive():
      some(newTerminalLive(paintOf(g, osErr)))
    else:
      none(Live)
  var shown = false
  let terrain = ensureTerrain(
    g,
    st.store,
    commandName,
    say,
    proc(done, total: int) {.closure, raises: [].} =
      if live.isSome and (done == total or live.get.due()):
        shown = true
        live.get.show(fillingLines(done, total))
    ,
  )
  if live.isSome:
    if shown:
      let all = terrain.filled.rides + terrain.filled.waiting
      live.get.keep(fillingLines(all, all))
    else:
      live.get.finish()
  let waiting = waitingText(terrain)
  if waiting.isSome:
    g.warn waiting.get
  let climbing =
    if canLive():
      some(newTerminalLive(paintOf(g, osErr)))
    else:
      none(Live)
  shown = false
  result = ensureClimbs(
    st,
    proc(done, total: int, soFar: Worked) {.closure, raises: [].} =
      if climbing.isSome and (done == total or climbing.get.due()):
        shown = true
        climbing.get.show(climbingLines(done, total, soFar))
    ,
  )
  if climbing.isSome:
    if shown:
      climbing.get.keep(climbingLines(result.activities, result.activities, result))
    else:
      climbing.get.finish()
  if result.waiting > 0:
    let rides = counted(result.waiting, "activity", "activities")
    g.warn fmt"the climbs of {rides} wait for the heights of the ground"

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch climbs ARGS`; returns the exit status.
  let values = climbValues(g.extensions.get(valuePoint))
  let parsed = parseArgs(args, values)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut), values)
    return exitOk
  of pkProblem:
    return usageError(g, "nch climbs", usageText(g.room(osErr), values), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch climbs", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, "nch climbs", e.msg)
  try:
    # the lists for tidying, and the changes, need no working out of climbs
    case p.action
    of caDuplicates:
      g.showAll(osOut, duplicateLines(duplicateGroups(st), g.room(osOut)))
      return exitOk
    of caRetired:
      let rows = allSegments(st, retired = true)
      if rows.len == 0:
        g.show(osOut, ~"no climbs are retired")
      else:
        g.showAll(osOut, segmentLines(rows, g.room(osOut)))
      return exitOk
    of caEdit:
      return editClimb(g, st, p.edit)
    of caDeleteAll:
      return deleteClimbs(g, st, parsed.yOrN)
    of caList:
      discard
    let worked = workOut(g, st)
    if worked.activities > 0:
      g.done(plain(workedText(worked)))
      g.log.log(
        lvInfo,
        commandName,
        leDone,
        fmt"worked out {counted(worked.activities, ""activity"", ""activities"")}: {counted(worked.segments, ""new climb"", ""new climbs"")}, {counted(worked.efforts, ""effort"", ""efforts"")}",
      )
    # names for the climbs that have none yet: from the places near them, fetched the first time
    discard nameClimbs(
      g,
      st,
      commandName,
      proc(line: Line) {.closure, raises: [].} =
        g.show(osErr, line),
    )
    let list = p.list
    var ids: seq[int64]
    var used: seq[string] # (the values used to filter or sort: each is seen)
    for r in list.criteria.ranges:
      used.add r.value.name
    case list.search.kind
    of seSelection:
      let order = list.order.get(keptClimbOrder(st))
      used.add order.mapIt(it.key.name)
      if list.search.select:
        st.reorderClimbSelection(order.words)
      ids = chosenClimbs(st, order)
      if ids.len == 0:
        g.tell(
          osOut,
          ~"no climbs are selected: `nch climbs CRITERIA --select` chooses climbs (`nch climbs --ridden --select`: those of the selected activities), `nch climbs --all` lists every climb",
        )
        return exitOk
    of seAll, seFound:
      let order = list.order.get(defaultClimbOrder)
      used.add order.mapIt(it.key.name)
      let found = foundClimbs(
        st, list.criteria, list.search.searchedAmong, list.search.addsSelection, order
      )
      for note in found.notes:
        g.say osErr, note & "\n"
      ids = found.ids
      if list.search.select:
        st.replaceClimbSelection(ids, order.words)
        g.log.log(lvInfo, commandName, leSaved, counted(ids.len, "climb", "climbs"))
      if list.search.kind == seAll:
        # (--all: every climb, and how many are hidden)
        let hidden = countRetired(st)
        if hidden > 0:
          g.warn retiredText(hidden)
      if ids.len == 0:
        let what =
          if list.search.select: " (the climbs selection is now empty)" else: ""
        g.show(osOut, ~"no climb meets the criteria{what}")
        return exitOk
    let columns = columnsOf(values, used)
    let extra = columns.filterIt(not it.shown) # (the description has the others)
    for l in summaryLines(
      summaries(st, ids.reversed, extra),
        # (the first is printed last, next to the prompt)
      list.attempts.everyone,
      list.attempts.verbose,
      local(),
      g.room(osOut),
      extra,
    ):
      g.show(osOut, l)
    # (the last line, as the activities': the count in the selection's style when the climbs listed are the selection)
    let total = countLive(st)
    g.done(
      listDone(
        ids.len,
        some(total),
        "climb",
        "climbs",
        list.search.isSelection,
        not g.colour[osOut],
        totalsText(st, columns, ids),
      )
    )
    exitOk
  except StoreError, DownloadError:
    failure(g, "nch climbs", getCurrentExceptionMsg())

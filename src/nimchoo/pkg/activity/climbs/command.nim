## `nch climbs`: the climbs.  With no arguments the climbs selection, with the time of each and where it ranks; criteria
## (`found.nim`) or `--all` search every climb, and `--select` keeps what they find as the selection (as `nch activities`
## does); an `ACTION` (`--retire`, `--unretire`, `--distinct`) acts on what the search finds, and `--retired` and `--duplicates` are
## criteria for tidying; `--edit NAME` changes one's name.  The climbs of the activities that have not been looked at are worked out by an
## import and, for any still lacking, by this command (the tasks `climbs` and `climb-names` of `upkeep/tasks`,
## which it asks for before it reads), and kept (see work.nim).  The climbs are shared by all users.

import std/[options, sequtils, sets, strformat, times]
import ../../../core/[ask, errors, extension, globals, line, logfile]
import ../../library/args/[args, usage]
import ../../library/groups/groups
import ../../library/near/near
import ../../library/ui/[pager, style, units, vocabulary, window]
import ../../resource/db/[statement, store]
import ../../spine/user/session
import ../../registry/subject/[sort, steps, values]
import ../../registry/upkeep/[step, upkeep]
import ../segments/edit
import ./[attempts, byname, chosen, found, naming, params, report, sorting, work]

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
        Step(
          line: ~"start with all the climbs that are not retired (with `--retired`, those that are)."
        ),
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

const notes =
  ~~"""
  The climbs are shared by all users (`--user` says whose selection is used, and whose attempts are "yours").
  """ &
  @[windowNote]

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

proc markDistinct(
    g: Globals, st: Session, ids: seq[int64]
): int {.raises: [StoreError].} =
  ## `--distinct`: the near copies among the climbs `ids` are not duplicates.
  let among = ids.toHashSet
  var pairs: seq[int64] # (lo, hi, lo, hi ...)
  for (a, b) in copyPairs(st):
    if a in among and b in among:
      pairs.add a
      pairs.add b
  st.writing:
    var k = 0
    while k < pairs.len:
      st.db.execute(
        "insert into climb_distinct(lo_id, hi_id) values (:lo, :hi)",
        lo = pairs[k],
        hi = pairs[k + 1],
      )
      k += 2
  let n = pairs.len div 2
  let said =
    if n == 0:
      ~"nothing to do: no two of {counted(ids.len, \"climb\", \"climbs\")} are near copies"
    else:
      ~"{counted(n, \"pair\", \"pairs\")} of near copies marked as not duplicates (`--duplicates` leaves them out)"
  if n > 0:
    g.log.log(lvInfo, commandName, leSaved, said.plainText)
  g.done(said)
  exitOk

proc actOn(
    g: Globals, st: Session, act: Act, scope: Listing
): int {.raises: [StoreError].} =
  ## `ACTION`: retire the climbs the search finds (the selection, with no criteria), show them again, or mark the near
  ## copies among them as not duplicates.
  let ids =
    case scope.search.kind
    of seSelection:
      chosenClimbs(st)
    of seAll, seFound:
      foundClimbs(st, scope.criteria, scope.search.searchedAmong).ids
  if act == acDistinct:
    return markDistinct(g, st, ids)
  let retiring = act == acRetire
  let changing = st.db.query(
    int64,
    "select id from segment where id in (select value from json_each(:ids)) and retired = :was",
    ids = jsonList(ids),
    was = ord(not retiring),
  )
  st.writing:
    for id in changing:
      setRetired(st, id, retiring)
  let n = counted(changing.len, "climb", "climbs")
  let said =
    if changing.len == 0:
      ~"nothing to do: {counted(ids.len, \"climb\", \"climbs\")} found, none to change"
    elif retiring:
      ~"retired {n}: hidden from the searches (`nch climbs --retired` finds them; `--unretire` shows them again)"
    else:
      ~"{n} shown again"
  if changing.len > 0:
    g.log.log(lvInfo, commandName, leSaved, said.plainText)
  g.done(said)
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
    of caAct:
      return actOn(g, st, p.act, p.scope)
    of caEdit:
      return editClimb(g, st, p.edit)
    of caDeleteAll:
      return deleteClimbs(g, st, parsed.yOrN)
    of caList:
      discard
    # the climbs of the rides not looked at, and the names of the climbs that have none, before they are read
    let kept = bringUpToDate(g, st, commandName, shAll, @["climb-names"])
    g.sayAdvisories(commandName, kept)
    if not kept.ok:
      return exitFailure
    let list = p.list
    var ids: seq[int64]
    var groups: seq[int] # (each row's group of near copies; none: each row its own)
    var used: seq[string] # (the values used to filter or sort: each is seen)
    for r in list.criteria.ranges:
      used.add r.value.name
    if list.criteria.duplicates:
      used.add "efforts" # (the more ridden of near copies is the one to keep)
    case list.search.kind
    of seSelection:
      # (the selection, in its own order or the one given: kept with it if asked)
      if list.order.isSome:
        used.add list.order.get.mapIt(it.key.name)
      ids = chosenClimbs(st, list.order)
      if list.search.select and list.order.isSome:
        st.replaceClimbSelection(ids)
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
      if list.criteria.duplicates and list.order.isNone:
        # (near copies together, each group shaded as one: the choice is among them)
        let grouped = groupedByCopies(st, ids)
        ids = grouped.concat
        groups = groupNumbers(ids, grouped)
      if list.search.select:
        st.replaceClimbSelection(ids)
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
    let listed = summaries(st, ids, extra)
    let shown = proc(room: Room): tuple[lines: seq[Line], attempts: seq[bool]] =
      summaryLines(
        listed,
        list.attempts.everyone,
        list.attempts.verbose,
        local(),
        room,
        extra,
        groups,
      )
    # (the last line, as the activities': the count in the selection's style when the climbs listed are the selection)
    let total = countLive(st)
    let last = doneLine(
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
    let marked = g.room(osOut).marked
    showText(
      g,
      shown(g.room(osOut)).lines,
      proc(room: Room): Laid =
        let natural = shown(Room(columns: unbounded, marked: marked))
        var t = tableOf(natural.lines, room, headed = true)
        for k, attempt in natural.attempts:
          if attempt: # (not a row of the table: it moves whole)
            t.frozen[k] = 0
        t,
      some(last),
    )
    exitOk
  except StoreError, DownloadError:
    failure(g, "nch climbs", getCurrentExceptionMsg())

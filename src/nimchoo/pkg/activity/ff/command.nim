## `nch ff`: the models, the named sets of variables of the training impulse and of the fitness and fatigue curves
## (see calc.nim), and the models selection.  A model is an editable type (`editable`: listed by name, added, edited,
## deleted) and a subject (its selection follows the steps of `subject/steps`).  The program's model, `default`, is made at a
## rebuild and selected for a new user (made again then if it was deleted); otherwise it is like the others.  The impulses of a model are worked out when they are wanted (see `nch ff`).

import std/[options, sequtils, strformat]
import ../../../core/[ask, errors, globals, logfile]
import ../../library/args/[args, usage]
import ../../library/editable/editable
import ../../library/ui/[pager, vocabulary]
import ../../resource/db/store
import ../../spine/user/session
import ../../registry/subject/steps
import ../tags/tag
import ./[calc, models, params]

{.push raises: [].}

const commandName* = "ff" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch ff`, described (for tab completion).
  modelSpec().argsDoc

func intro(): seq[Line] =
  ## The introduction: what a model is, and the steps of a search (`subject/steps`).
  @[
    ~"show the models selection: the models whose fitness, fatigue and form the views show.  a model is a named set of the variables of the training impulse and of the curves made from it, and of which activities count (by their tags).  the program makes one, `default` (the original's), which a new user starts with selected; it can be edited or deleted like any other (a new user, or a rebuild, makes it again), or copied (`--add NAME --base default`, then the values that differ).  models belong to no user; the selection is each user's.",
    ~"with `--names` (or `--all`), the models listed are found in these steps:",
  ] &
    stepLines(
      @[
        Step(line: ~"start with all the models."),
        withinStep(words),
        Step(line: ~"keep those whose names match any of the patterns."),
        alsoStep(words),
        Step(line: ~"if `--delete`, delete the result, and stop."),
        selectStep(words),
        displayStep(words),
      ],
      @[
        skippedLine(words) &
          ~"  `--add` copies the model `--base` names, then uses the values given; with no `--base`, every value is given (but `--tags`, which may be left out); a model keeps no tie to the one it was copied from.  an edit that changes the impulse (`--gamma`, `--zero`, `--one`) deletes the impulses worked out with the model, and they are worked out again when wanted."
      ],
    )

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction and the options, wrapped to the room.
  usageOf(commandName, headOptions, modelSpec().argsDoc, room, intro())

proc patternsOf(names: seq[string]): seq[TagPattern] =
  for n in names:
    result.add parsePattern(n).pattern.get # (checked by the parse)

proc found(
    st: Session, a: Action[Model], s: Search
): seq[Model] {.raises: [StoreError].} =
  ## What the steps find: with no criteria and no `--all`, the selection.
  case s.kind
  of seSelection:
    selectedModels(st.db, st.userId)
  of seAll, seFound:
    searchModels(
      st.db, st.userId, patternsOf(a.names), s.searchedAmong, s.addsSelection
    )

proc list(
    g: Globals, st: Session, a: Action[Model], s: Search
): int {.raises: [StoreError].} =
  let shown = found(st, a, s)
  if s.select:
    st.writing:
      replaceModelSelection(st.db, st.userId, shown.mapIt(it.id))
  let chosen = selectedModels(st.db, st.userId).mapIt(it.id)
  let marks = not g.colour[osOut]
  let total = loadModels(st.db).len
  g.showTabled(
    Tabled(
      table:
        table(modelKind(), shown, shown.mapIt(it.id in chosen), g.room(osOut).boundless),
      last: some(
        doneLine(
          listDone(shown.len, some(total), "model", "models", s.isSelection, marks)
        )
      ),
    )
  )
  exitOk

proc add(g: Globals, st: Session, a: Action[Model]): int {.raises: [StoreError].} =
  if findModel(st.db, a.name).isSome:
    return failure(g, "nch ff", ~"there is a model called {a.name} already")
  var base = defaultModel() # (with no `--base`, every value is given: `params.unbased`)
  if a.base.isSome:
    let b = findModel(st.db, a.base.get)
    if b.isNone:
      return failure(
        g, "nch ff", ~"there is no model called {a.base.get} (see `nch ff --all`)"
      )
    base = b.get
  var m = made(modelKind(), a, base)
  let why = problem(m)
  if why.isSome:
    return failure(g, "nch ff", why.get)
  st.writing:
    discard insertModel(st.db, m)
  let said = ~"made the model {m.name}"
  g.log.log(lvInfo, commandName, leSaved, said.text)
  g.done(said)
  exitOk

proc edit(g: Globals, st: Session, a: Action[Model]): int {.raises: [StoreError].} =
  let old = findModel(st.db, a.target)
  if old.isNone:
    return
      failure(g, "nch ff", ~"there is no model called {a.target} (see `nch ff --all`)")
  let m = edited(modelKind(), a, old.get)
  if a.newName.isSome:
    let other = findModel(st.db, m.name)
    if other.isSome and other.get.id != m.id:
      return failure(g, "nch ff", ~"there is a model called {other.get.name} already")
  let why = problem(m)
  if why.isSome:
    return failure(g, "nch ff", why.get)
  st.writing:
    updateModel(st.db, old.get, m)
  var said = ~"changed the model {m.name}"
  if not sameImpulse(old.get, m):
    said.add ~" (its impulses will be worked out again when wanted)"
  g.log.log(lvInfo, commandName, leSaved, said.text)
  g.done(said)
  exitOk

proc delete(
    g: Globals, st: Session, a: Action[Model], s: Search, yOrN: YesOrNo
): int {.raises: [StoreError].} =
  let doomed = found(st, a, s)
  if doomed.len == 0:
    g.warn(~"no model to delete")
    return exitOk
  let names = sayList(doomed.mapIt(it.name))
  let what =
    if doomed.len == 1:
      fmt"the model {names}"
    else:
      fmt"{doomed.len} models, {names}"
  let refused = askDelete(g, fmt"{what}, with their impulses", yOrN)
  if refused.isSome:
    return refused.get
  st.writing:
    deleteModels(st.db, doomed.mapIt(it.id))
  let said = fmt"deleted {what}"
  g.log.log(lvInfo, commandName, leDeleted, said)
  g.sayDeleted(said)
  exitOk

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch ff ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch ff", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch ff", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, "nch ff", e.msg)
  try:
    case p.action.kind
    of akList:
      list(g, st, p.action, p.search)
    of akAdd:
      add(g, st, p.action)
    of akEdit:
      edit(g, st, p.action)
    of akDelete:
      delete(g, st, p.action, p.search, parsed.yOrN)
  except StoreError as e:
    failure(g, "nch ff", e.msg)
  finally:
    st.close()

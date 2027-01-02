## `nch impulses` and `nch models`: a user's impulses (named ways to work out the training impulse of a ride:
## calc.nim) and models (the curves that impulses add up to: curve.nim).  Both are editable types (`editable`: listed
## by name, added, edited, deleted) with a selection that follows the steps of `subject/steps`, so what the commands
## do is written once.

import std/[options, sequtils, strformat, strutils, tables]
import ../../../core/[ask, errors, globals, line, logfile, markup, modes]
import ../../library/args/[args, usage]
import ../../library/editable/editable
import ../../library/ui/[pager, vocabulary]
import ../../resource/db/[sqltext, store]
import ../../spine/user/session
import ../../registry/subject/steps
import ../tags/tag
import ./[calc, curve, keep, models, params]

{.push raises: [].}

const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, they read

proc argsOf*[T: Named](g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of the command, described (for tab completion).
  docsOf(T)

func opening(T: typedesc[Named]): Line =
  ## What the things are.
  when T is Impulse:
    ~"show the impulses selection.  an impulse is a named way to work out how much a ride trained you, from its heart rate: the sum over the ride of ((zone - ZERO) / (ONE - ZERO)) ^ GAMMA.  the first selected, by name, is the one that rides are listed, sorted and shaded by.  a model (`nch models`) adds up the impulses of the rides.  everyone starts with one, `default`, selected, which can be edited or deleted like any other; each user has their own."
  else:
    ~"show the models selection.  a model is a curve over time: the average impulse a day of the rides that count (by their tags), each ride fading away with the decay time.  any number of models can use an impulse (`nch impulses`), with different decay times or tags.  everyone starts with two, selected, which can be edited or deleted like any other: `fitness` (42 days) and `fatigue` (7 days), which the calendar's shades are of.  each user has their own."

func closing(T: typedesc[Named]): Line =
  ## What an edit does to the lumps.
  when T is Impulse:
    ~"  an edit of a value changes every model that uses the impulse; what it gives for each ride is worked out again when wanted.  deleting an impulse deletes the models that use it."
  else:
    ~""

func intro(T: typedesc[Named]): seq[Line] =
  ## The introduction: what the things are, and the steps of a search (`subject/steps`).
  let words = wordsOf(T)
  let one = kindOf(T).one
  @[
    opening(T),
    ~"with `--names` (or `--all`), the {words.things} listed are found in these steps:",
  ] &
    stepLines(
      @[
        Step(line: ~"start with all your {words.things}."),
        withinStep(words),
        Step(line: ~"keep those whose names match any of the patterns."),
        alsoStep(words),
        Step(line: ~"if `--delete`, delete the result, and stop."),
        selectStep(words),
        displayStep(words),
      ],
      @[
        skippedLine(words) &
          ~"  `--add` copies the {one} `--base` names, then uses the values given; with no `--base`, every value is given; the new {one} keeps no tie to the one it was copied from." &
          closing(T)
      ],
    )

proc usageText(T: typedesc[Named], room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction and the options, wrapped to the room.
  usageOf(commandOf(T), headOptions, docsOf(T), room, intro(T))

func calling(T: typedesc[Named]): string =
  ## The command, as a failure names it.
  "nch " & commandOf(T)

proc found[T: Named](
    st: Session, a: Action[T], s: Search
): seq[T] {.raises: [StoreError].} =
  ## What the steps find: with no criteria and no `--all`, the selection.
  let which =
    case s.kind
    of seSelection:
      selectedOnes()
    of seAll, seFound:
      # (the patterns were checked by the parse)
      foundBy(
        a.names.mapIt(parsePattern(it).pattern.get), s.searchedAmong, s.addsSelection
      )
  load(st.db, st.userId, T, which)

func namesLine(names: seq[string]): Line =
  plain(names.join(", "))

proc moreColumns(
    st: Session, things: seq[Impulse]
): seq[Column] {.raises: [StoreError].} =
  ## The models made from each impulse.
  var names: Table[string, seq[string]]
  for m in load(st.db, st.userId, Model):
    names.mgetOrPut(m.impulse).add m.name
  @[(heading: "models", cells: things.mapIt(namesLine(names.getOrDefault(it.name))))]

proc moreColumns(st: Session, things: seq[Model]): seq[Column] =
  @[]

proc list[T: Named](
    g: Globals, st: Session, a: Action[T], s: Search
): int {.raises: [StoreError].} =
  let words = wordsOf(T)
  var shown = found(st, a, s)
  if s.select:
    if shown.len == 0:
      return failure(g, calling(T), nothingToSelect(words))
    st.writing:
      selectOnly(st.db, st.userId, shown)
    for t in shown.mitems:
      t.selected = true
  let kind = kindOf(T)
  let total = load(st.db, st.userId, T).len
  g.showTabled(
    Tabled(
      table: table(
        kind,
        shown,
        shown.mapIt(it.selected),
        g.room(osOut).boundless,
        moreColumns(st, shown),
      ),
      last: some(
        doneLine(listDone(shown.len, some(total), kind.one, kind.many, s.isSelection))
      ),
    )
  )
  exitOk

func noSuch(T: typedesc[Named], name: string): Line =
  let (one, command) = (kindOf(T).one, commandOf(T))
  ~"there is no {one} called {name} (see `nch {command} --all`)"

func taken(T: typedesc[Named], name: string): Line =
  let one = kindOf(T).one
  let aThing = article(one) & one
  ~"there is {aThing} called {name} already"

proc wrong(st: Session, i: var Impulse): Option[Line] =
  ## What is wrong with an impulse (none if nothing is).
  problem(i).map(plain)

proc wrong(st: Session, m: var Model): Option[Line] {.raises: [StoreError].} =
  ## What is wrong with a model (none if nothing is); its impulse is named as the impulse is.
  let why = problem(m)
  if why.isSome:
    return some(plain(why.get))
  let i = find(st.db, st.userId, Impulse, m.impulse)
  if i.isNone:
    return some(noSuch(Impulse, m.impulse))
  m.impulse = i.get.name

proc saved(g: Globals, T: typedesc[Named], said: Line): int =
  g.log.log(lvInfo, commandOf(T), leSaved, said.text)
  g.done(said)
  exitOk

proc add[T: Named](
    g: Globals, st: Session, a: Action[T]
): int {.raises: [StoreError].} =
  let kind = kindOf(T)
  var base = T() # (with no `--base`, every value is given: `params.unbased`)
  if a.base.isSome:
    let b = find(st.db, st.userId, T, a.base.get)
    if b.isNone:
      return failure(g, calling(T), noSuch(T, a.base.get))
    base = b.get
    base.selected = false
  var t = made(kind, a, base)
  let why = wrong(st, t)
  if why.isSome:
    return failure(g, calling(T), why.get)
  let there = find(st.db, st.userId, T, a.name)
  if there.isSome and sameValues(there.get, t):
    g.done(
      ~"nothing to do: the {kind.one} {t.name} is there already, with these values"
    )
    return exitOk
  if there.isSome and g.repeating.isNil:
    return failure(g, calling(T), taken(T, a.name))
  st.writing:
    if there.isSome: # (the script of settings says what it is: `keep`)
      update(st.db, st.userId, there.get, t)
    else:
      insert(st.db, st.userId, t)
  g.keep(st, t)
  saved(g, T, ~"made the {kind.one} {t.name}")

proc usersOf(st: Session, things: seq[Impulse]): seq[Model] {.raises: [StoreError].} =
  ## The models that go, or whose lines change, with the impulses.
  modelsOf(st.db, st.userId, things)

proc usersOf(st: Session, things: seq[Model]): seq[Model] =
  @[]

proc edit[T: Named](
    g: Globals, st: Session, a: Action[T]
): int {.raises: [StoreError].} =
  let kind = kindOf(T)
  let old = find(st.db, st.userId, T, a.target)
  if old.isNone:
    return failure(g, calling(T), noSuch(T, a.target))
  var t = edited(kind, a, old.get)
  if a.newName.isSome:
    let other = find(st.db, st.userId, T, t.name)
    if other.isSome and other.get.name != old.get.name:
      return failure(g, calling(T), taken(T, other.get.name))
  let why = wrong(st, t)
  if why.isSome:
    return failure(g, calling(T), why.get)
  st.writing:
    update(st.db, st.userId, old.get, t)
  g.keep(st, t)
  if old.get.name != t.name:
    for m in usersOf(st, @[t]):
      g.keep(st, m)
    g.forget(st, T, old.get.name)
      # (last: deleting an impulse deletes the models still made from it)
  saved(g, T, ~"changed the {kind.one} {t.name}")

func naming(names: seq[string], one, many: string): string =
  ## "the model x", "2 models, x and y"
  if names.len == 1:
    fmt"the {one} {names[0]}"
  else:
    fmt"{names.len} {many}, {sayList(names)}"

proc delete[T: Named](
    g: Globals, st: Session, a: Action[T], s: Search, yOrN: YesOrNo
): int {.raises: [StoreError].} =
  let kind = kindOf(T)
  let doomed = found(st, a, s)
  if doomed.len == 0:
    g.warn(~"no {kind.one} to delete")
    return exitOk
  var what = naming(doomed.mapIt(it.name), kind.one, kind.many)
  let users = usersOf(st, doomed)
  if users.len > 0:
    let models = naming(users.mapIt(it.name), "model", "models")
    let source = (if doomed.len == 1: "it" else: "them")
    what.add fmt" (and {models}, made from {source})"
  let refused = askDelete(g, what, yOrN)
  if refused.isSome:
    return refused.get
  st.writing:
    delete(st.db, doomed)
  for m in users:
    g.forget(st, Model, m.name)
  for t in doomed:
    g.forget(st, T, t.name)
  let said = fmt"deleted {what}"
  g.log.log(lvInfo, commandOf(T), leDeleted, said)
  g.sayDeleted(said)
  exitOk

proc runOf*[T: Named](g: Globals, args: seq[string]): int {.nimcall, raises: [].} =
  ## Entry point for `nch impulses ARGS` and `nch models ARGS`; returns the exit status.
  let parsed = parseArgs(T, args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(T, g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, calling(T), usageText(T, g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, calling(T), parsed.fix, runOf[T])
  of pkOk:
    discard
  let p = parsed.params
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, calling(T), e.msg)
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
    failure(g, calling(T), e.msg)
  finally:
    st.close()

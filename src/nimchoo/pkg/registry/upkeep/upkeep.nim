## What is kept up to date in the database, whoever changed it: an extension point of this package.  Each contribution
## is a task that brings one thing up to date (the terrain heights of the rides that lack them, their ascent ...),
## named, with the tasks it needs done first and the tables it writes.  A change runs them (the import runs them all,
## before `importer/after`), and so does a command that reads a table one writes (`tasksReading`: what reads `climb`
## runs `climbs`), so that what a change could not do (a tile that could not be had) is done when it is wanted.  A task
## does nothing when there is nothing to do, and finds that out quickly (a count in sql).  Two `nch` may run a task at
## once (an import and a `landmarks --add`): a task that reads what is to do and then does it a piece at a time finds,
## as it writes each piece, that another may have done it (a write that keeps the row there, or a look in the
## transaction that writes), and is not stopped by it.

import std/[sequtils, sets, strutils, tables]
import ../../../core/[errors, extension, globals, line, ownership]
import ../../spine/user/session
import ./step

{.push raises: [].}

type Upkeep* = object
  name*: string ## what it keeps, as the tasks that need it name it: "terrain"
  needs*: seq[string]
    ## the tasks it needs done first (they are run with it, and before it: `inOrder`)
  keeps*: seq[string]
    ## the tables it writes its work to (not what it fetches to do it: the places of `names`): what reads one of them
    ## has it run first (`tasksReading`)
  run*: proc(st: Session, ctx: StepContext): seq[StepReport] {.
    nimcall, raises: [StoreError, DownloadError]
  .}
    ## bring it up to date, showing how far it has got; what it has to say, a line each (none: nothing)
  failed*: string
    ## said when it raised: "the terrain heights of the activities that lack them could not be stored"

const upkeepPoint* = extensionPoint(Upkeep, "upkeep/tasks")
  ## What is kept up to date (dev/PACKAGES.md, "Extension points").

func wantedOf(tasks: seq[Upkeep], names: seq[string]): HashSet[string] =
  ## The names, with what they need, and what that needs.
  var todo = names
  while todo.len > 0:
    let name = todo.pop
    if name notin result:
      result.incl name
      let task = tasks.filterIt(it.name == name)
      doAssert task.len == 1, "no upkeep task is called " & name
      todo.add task[0].needs

func inOrder*(tasks: seq[Upkeep]): seq[Upkeep] =
  ## The tasks, each after those it needs (otherwise in the order given).
  let names = tasks.mapIt(it.name).toHashSet
  var done: HashSet[string]
  var left = tasks
  while left.len > 0:
    var next = -1
    for i, t in left:
      if t.needs.allIt(it in done or it notin names):
        next = i
        break
    doAssert next >= 0,
      "the upkeep tasks need each other: " & left.mapIt(it.name).join(", ")
    result.add left[next]
    done.incl left[next].name
    left.delete(next)

func allTasks*(g: Globals): seq[string] =
  ## The name of every task (what a change of the activities runs: the import).
  g.extensions.get(upkeepPoint).mapIt(it.name)

func tasksReading*(g: Globals, tables: seq[string]): seq[string] =
  ## The tasks whose work `tables` hold: those that write one of them, or a table a view among them reads.
  let views = viewTables(g.fragments)
  var read = tables.toHashSet
  var todo = tables
  while todo.len > 0:
    for t in views.getOrDefault(todo.pop):
      if t notin read:
        read.incl t
        todo.add t
  for task in g.extensions.get(upkeepPoint):
    if task.keeps.anyIt(it in read):
      result.add task.name

proc bringUpToDate*(
    g: Globals, st: Session, command: string, shown: Shown, names: seq[string]
): Done =
  ## Run the tasks called `names`, with those they need, in dependency order, as `command` (`runStep`, showing what
  ## `shown` says); what they said and what they could not do (one failing does not stop the others).
  let tasks = g.extensions.get(upkeepPoint)
  let wanted = wantedOf(tasks, names)
  for task in inOrder(tasks):
    if task.name in wanted:
      result = result & runStep(g, st, command, shown, task.failed, task.run)

proc upkept*(
    g: Globals, st: Session, command: string, tables: seq[string]
): seq[Line] {.raises: [StoreError].} =
  ## For a view, as `command`: the tasks whose work `tables` hold (`tasksReading`), shown by the view (`shNothing`):
  ## their warnings and advisories, as lines (what they did is in the log); a `StoreError` if one could not be done (the
  ## view fails, saying why).
  let done = bringUpToDate(g, st, command, shNothing, tasksReading(g, tables))
  if not done.ok:
    raiseStore(done.failures.join("; "))
  done.said.filterIt(it.kind in {rkWarning, rkAdvisory}).mapIt(it.line)

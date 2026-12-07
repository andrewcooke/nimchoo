## What is kept up to date in the database, whoever changed it: an extension point of this package.  Each contribution is a
## task that brings one thing up to date (the terrain heights of the rides that lack them, their ascent ...), named, with
## the tasks it needs done first.  A change runs them (the import runs them all, before `importer/after`), and so does a
## command that reads what one keeps, asking for that one (`nch climbs` asks for `terrain`), so that what a change could
## not do (a tile that could not be had) is done when it is wanted.  A task does nothing when there is nothing to do, and
## finds that out quickly (a count in sql).

import std/[sequtils, sets]
import ../../../core/[errors, extension, globals]
import ../user/session
import ./step

{.push raises: [].}

type Upkeep* = object
  name*: string ## what it keeps, as the tasks that need it name it: "terrain"
  needs*: seq[string]
    ## the tasks it needs done first (they are run with it; its package depends on theirs, so they come first)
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

proc bringUpToDate*(
    g: Globals, st: Session, command: string, quiet: bool, names: seq[string] = @[]
): bool =
  ## Run the tasks called `names` (none: all), with those they need, in dependency order, as `command` (`runStep`: shown
  ## unless `quiet`); false if one failed (said; the others still run).
  let tasks = g.extensions.get(upkeepPoint)
  let wanted =
    if names.len == 0:
      tasks.mapIt(it.name).toHashSet
    else:
      wantedOf(tasks, names)
  result = true
  for task in tasks:
    if task.name in wanted:
      if not runStep(g, st, command, quiet, task.failed, task.run):
        result = false

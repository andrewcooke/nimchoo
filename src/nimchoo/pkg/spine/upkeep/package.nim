## Keeping what is worked out from the activities up to date, whoever changed them (`upkeep/tasks`).
##
## * **The point** (`upkeep.nim`): a package that keeps something worked out from the activities (the terrain heights,
##   the ascent) contributes a task that brings it up to date, named, with the tasks it needs first.  What changes the
##   activities runs them all (`nch import`, before `importer/after`); a command that reads what a task keeps asks for that
##   one first (`nch climbs`: `terrain`), so that what could not be done at the change (a tile that could not be had) is
##   done when it is wanted.  A task with nothing to do finds that out with a count, and does nothing.
## * **A step** (`step.nim`): how a piece of work that follows a command is run and seen (the lines that follow it on a
##   terminal, what it says on the screen and in the log, its failure), for these tasks and for `importer/after`.

import ../../../core/[extension, manifest]
import ./upkeep

const package* = Package(
  depends: @["ui", "user"],
  defines: @[
    pointDecl(
      upkeepPoint,
      ptkPipeline,
      summary =
        "what is kept up to date, whoever changed the activities (the terrain heights, the ascent): a named task each, run by a change and by what reads it",
    )
  ],
)

## Keeping what is worked out from the activities up to date, whoever changed them (`upkeep/tasks`).
##
## * **The point** (`upkeep.nim`): a package that keeps something worked out from the activities (the terrain heights,
##   the ascent, the climbs and their names, the names of the rides, the impulses) contributes a task that brings it up
##   to date, named, with the tasks it needs first and the tables it writes.  What changes the activities runs them (`nch import` all of them,
##   before `importer/after`; `nch landmarks` the names); what reads the work of a task asks for it first (`nch climbs`,
##   `nch activities` for the values and criteria it uses, a view for its frames, shades and sections: `upkept`), each
##   from the tables it reads (`tasksReading`: the tasks that write them, or what an SQL view among them reads), so that what could not
##   be done at the change (a tile that could not be had) is done when it is wanted.  A task with nothing to do finds
##   that out with a count, and does nothing.
## * **A step** (`step.nim`): how a piece of work that follows a command is run and seen (the lines that follow it on a
##   terminal, what it says, its failure: in the log, and on the screen or back to the caller, `Shown`), for these tasks
##   and for `importer/after`.
## * **A registry** so that the views may use it (they use no spine package but `user`): the tasks are an open list that
##   the views and the activity packages share.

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

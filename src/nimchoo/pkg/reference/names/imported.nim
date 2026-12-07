## What `names` does once an import has finished (the point `importer/after`): it names every activity that has no name
## (not only the new ones: what a run left unnamed, offline or failing, is named by the next), so that the names are
## decided in the run that imports.

import std/options
import ../../../core/[errors, ids, line, logfile, markup]
import ../../library/ui/[style, units]
import ../../spine/importer/[after, named]
import ../../spine/upkeep/step
import ../../spine/user/session
import ./[naming, open]

{.push raises: [].}

func namingLines*(done, total: int): seq[Line] =
  ## The line that follows the work, as the import's do: "naming 120 / 1,114 activities".
  let (d, t) = (count(done), count(total))
  @[~"<em naming {d}> / {t} activities"]

proc nameImported(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Name the activities that have none, the line of `namingLines` following it; say what was done.  The GPS errors go to
  ## the log.
  let todo = pending(st.store).len
  if todo == 0:
    return
  let names = openNames(ctx.g, st.store, "import", ctx.say)
  if names.isNone:
    let left = counted(todo, "activity", "activities")
    return @[
      StepReport(
        text:
          "no names yet for " & left & ": there is no cache directory to keep them in",
        style: styleName"warn",
      )
    ]
  let named = ensureActivityNames(
    st.store,
    names.get,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(namingLines(done, total), false),
  )
  ctx.show(namingLines(named.total, named.total), true)
  for e in named.gpsErrors:
    ctx.g.log.log(
      lvWarn,
      "import",
      leAdvisory,
      e.where & "  " & counted(e.searches, "search", "searches") &
        " for a place not made: positions too far apart (GPS errors)",
    )
  @[
    StepReport(
      text:
        "named " & counted(named.total, "activity", "activities") & ": " &
        named.detailText
    )
  ]

let nameNewActivities* = AfterImport(
  run: nameImported,
  failed: "the activities could not be named (the next `nch import` tries again)",
) ## after an import: the names of the activities that have none

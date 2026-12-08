## What `names` keeps up to date (the point `upkeep/tasks`): `ride-names`, the name of every activity that has none (the
## new ones, those a landmark made or deleted took the names of, and what a run left unnamed, offline or failing), so that
## the names are decided in the run that changed them.

import std/options
import ../../../core/[errors, ids, line, logfile, markup]
import ../../library/ui/[style, units]
import ../../resource/db/[sqltext, statement, store]
import ../../spine/importer/[named, passes]
import ../../spine/user/session
import ../../registry/upkeep/[step, upkeep]
import ./[changes, naming, open]

{.push raises: [].}

func namingLines(done, total: int): seq[Line] =
  ## The line that follows the work, as the import's do: "naming 120 / 1,114 activities".
  let (d, t) = (count(done), count(total))
  @[~"<em naming {d}> / {t} activities"]

proc nameRides(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Name the activities that have none, the line of `namingLines` following it; say what was done.  The GPS errors go to
  ## the log.
  let todo = pending(st.store).len
  if todo == 0:
    return
  let names = openNames(ctx.g, st.store, ctx.command, ctx.say)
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
      ctx.command,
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

const rideNamesTask* = Upkeep(
  name: "ride-names",
  run: nameRides,
  failed: "the activities could not be named (tried again when wanted)",
) ## the names of the activities that have none

proc forgetRideNames(
    st: Store, lon, lat, radiusM: float
) {.nimcall, raises: [StoreError].} =
  ## The rides whose route passes through the circle lose their names (null: not named yet), every user's.
  forgetNames(
    st,
    st.db.query(
      ActivityId,
      sqlOf("select a.id from activity a where ") &
        routePassesSql("a.id", "circle", lat, lon, radiusM),
    ),
  )

const rideNamesChange* = LandmarkChange(forget: forgetRideNames, task: "ride-names")
  ## a landmark made or deleted: the names of the rides through it

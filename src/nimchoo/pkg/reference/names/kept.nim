## What `names` keeps up to date (the point `upkeep/tasks`): `ride-names`, the name of every activity that has none (the
## new ones, those a landmark made or deleted took the names of, and what a run left unnamed, offline or failing), so that
## the names are decided in the run that changed them.

import std/[options, strutils]
import ../../../core/[errors, ids, line, markup]
import ../../library/ui/[style, units, vocabulary]
import ../../library/zoneinfo/zoneinfo
import ../../resource/db/[sqltext, statement, store]
import ../../spine/importer/[named, passes]
import ../../spine/user/session
import ../../registry/upkeep/[step, upkeep]
import ./[changes, naming, open]

{.push raises: [].}

func namingLines(done, total: int): seq[Line] =
  ## The line that follows the work (`progressLine`): "naming 120 / 1,114 activities".
  @[progressLine("naming", done, total, "activity", "activities")]

proc zoneReports(z: Zoned, zones: Zones): seq[StepReport] =
  ## What to say of the activities' time zones: a file that disagrees with the places (advisories), and what could not
  ## be worked out (warnings: those activities keep the zones their files give).
  for c in z.clashes:
    result.add StepReport(
      kind: rkAdvisory,
      line: plain(
        c.where & "  the file gives " & offsetText(c.file) &
          ", the places near its start " & c.zone & " (" & offsetText(c.places) & "): " &
          offsetText(c.places) & " is used"
      ),
    )
  if z.noRules.len > 0:
    result.add StepReport(
      kind: rkWarning,
      line: plain(
        if not zones.hasRules:
          "the rules of the time zones are not on this computer (" & zones.dir &
            "): the activities keep the zones their files give"
        else:
          "the rules of " & z.noRules.join(", ") & " are not in " & zones.dir &
            ": their activities keep the zones their files give"
      ),
    )
  if z.noZone > 0:
    result.add StepReport(
      kind: rkWarning,
      line: plain(
        counted(z.noZone, "activity has", "activities have") &
          " no time zone among the places near the start: they keep the zones their files give"
      ),
    )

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
        kind: rkWarning,
        line: ~"no names yet for {left}: there is no cache directory to keep them in",
      )
    ]
  var zones = openZones()
  let named = ensureActivityNames(
    st.store,
    names.get,
    zones,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(namingLines(done, total), false),
  )
  ctx.show(namingLines(named.total, named.total), true)
  let n = named.named + named.startOnly + named.nothing
  if n > 0:
    let rides = counted(n, "activity", "activities")
    result.add StepReport(line: ~"named {rides}")
    result.add StepReport(kind: rkDetail, line: plain(named.detailText))
  for l in named.unnamedLines:
    result.add StepReport(kind: rkWarning, line: l)
  for e in named.gpsErrors:
    result.add StepReport(
      kind: rkAdvisory,
      line: plain(
        e.where & "  " & counted(e.searches, "search", "searches") &
          " for a place not made: positions too far apart (GPS errors)"
      ),
    )
  result.add zoneReports(named.zones, zones)

const rideNamesTask* = Upkeep(
  name: "ride-names",
  keeps: @["activity_all"],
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
      sqlOf("select a.id from activity_all a where ") &
        # (the retired too: shown again, a name is up to date)
      routePassesSql("a.id", "circle", lat, lon, radiusM),
    ),
  )

const rideNamesChange* = LandmarkChange(forget: forgetRideNames, task: "ride-names")
  ## a landmark made or deleted: the names of the rides through it

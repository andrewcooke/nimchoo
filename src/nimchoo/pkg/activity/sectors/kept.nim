## What `sectors` keeps up to date (the point `upkeep/tasks`): `sectors`, the sectors of the chains not yet looked at
## (after `efforts`, which a new sector is matched with, and `climbs`, which a sector must not lie along), and
## `sector-names`, the names of the sectors that have none (after `sectors`).  Two tasks, as for the climbs: naming may
## wait for a download (the roads) when finding them need not.

import std/[options, strformat]
import ../../../core/[errors, line, markup]
import ../../library/ui/[style, units]
import ../../spine/user/session
import ../../reference/names/open
import ../../reference/roads/roads
import ../../registry/upkeep/[step, upkeep]
import ./[naming, work]

{.push raises: [].}

func sectorLines(done, total: int, found: Found): seq[Line] =
  ## The two lines that follow the work, as the import's do.
  ##
  ##     finding sectors 12 / 367 chains
  ##     sectors 9 · efforts 140
  let (d, t) = (count(done), count(total))
  let (n, e) = (count(found.sectors), count(found.efforts))
  @[
    ~"<em finding sectors {d}> / {t} chains",
    ~"<good sectors {n}><hide  · ><good efforts {e}>",
  ]

proc workOutSectors(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  let found = ensureSectors(
    st,
    proc(done, total: int, soFar: Found) {.closure, raises: [].} =
      ctx.show(sectorLines(done, total, soFar), false),
  )
  if found.chains > 0:
    ctx.show(sectorLines(found.chains, found.chains, found), true)
    let chains = counted(found.chains, "chain", "chains")
    let sectors = counted(found.sectors, "new sector", "new sectors")
    result.add StepReport(
      text:
        fmt"sectors from {chains}: {sectors}, {counted(found.efforts, ""effort"", ""efforts"")}"
    )

const sectorsTask* = Upkeep(
  name: "sectors",
  needs: @["efforts", "climbs"],
  run: workOutSectors,
  failed: "the sectors of the roads ridden often could not be worked out",
) ## the sectors of the chains not yet looked at

proc nameTheSectors(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  let r = openRoads(ctx.g, st, ctx.command, ctx.say)
  let n = openNames(ctx.g, st, ctx.command, ctx.say)
  if r.isNone or n.isNone:
    let waiting = namelessCount(st)
    if waiting > 0:
      result.add StepReport(
        text:
          fmt"{counted(waiting, ""sector"", ""sectors"")} left unnamed: there is no cache directory to keep the roads in",
        kind: rkWarning,
        style: styleName"warn",
      )
    return
  let named = nameSectors(st, r.get, n.get)
  if named.named + named.nothing > 0:
    let sectors = counted(named.named + named.nothing, "sector", "sectors")
    result.add StepReport(
      text:
        fmt"named {sectors}: {count(named.named)}, {count(named.nothing)} with nothing near"
    )
  if named.damaged.len > 0:
    result.add StepReport(
      text:
        counted(named.damaged.len, "sector has", "sectors have") &
        " a route that cannot be read (damaged data), and not named",
      kind: rkWarning,
      style: styleName"warn",
    )
  if named.left > 0:
    result.add StepReport(
      text:
        counted(named.left, "sector", "sectors") &
        " left unnamed (`--no-network`; the next run that may use the network names them)",
      kind: rkWarning,
      style: styleName"warn",
    )

const sectorNamesTask* = Upkeep(
  name: "sector-names",
  needs: @["sectors"],
  run: nameTheSectors,
  failed: "the sectors that have no name could not be named",
) ## the names of the sectors that have none

## What `segments` keeps up to date (the point `upkeep/tasks`): `segments`, the segments of the chains not yet looked at
## (after `efforts`, which a new segment is matched with, and `climbs`, which a segment must not lie along), and
## `segment-names`, the names of the segments that have none (after `segments`).  Two tasks, as for the climbs: naming may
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

func segmentLines(done, total: int, found: Found): seq[Line] =
  ## The two lines that follow the work, as the import's do.
  ##
  ##     finding segments 12 / 367 chains
  ##     segments 9 · efforts 140
  let (d, t) = (count(done), count(total))
  let (n, e) = (count(found.segments), count(found.efforts))
  @[
    ~"<em finding segments {d}> / {t} chains",
    ~"<good segments {n}><hide  · ><good efforts {e}>",
  ]

proc workOutSegments(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  let found = ensureSegments(
    st,
    proc(done, total: int, soFar: Found) {.closure, raises: [].} =
      ctx.show(segmentLines(done, total, soFar), false),
  )
  if found.chains > 0:
    ctx.show(segmentLines(found.chains, found.chains, found), true)
    let chains = counted(found.chains, "chain", "chains")
    let segments = counted(found.segments, "new segment", "new segments")
    let replacing =
      if found.replaced > 0:
        " (in place of " &
          counted(found.replaced, "segment ridden less", "segments ridden less") & ")"
      else:
        ""
    result.add StepReport(
      text:
        fmt"segments from {chains}: {segments}{replacing}, {counted(found.efforts, ""effort"", ""efforts"")}"
    )

const segmentsTask* = Upkeep(
  name: "segments",
  needs: @["efforts", "climbs"],
  run: workOutSegments,
  failed: "the segments of the roads ridden often could not be worked out",
) ## the segments of the chains not yet looked at

proc nameTheSegments(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  let r = openRoads(ctx.g, st, ctx.command, ctx.say)
  let n = openNames(ctx.g, st, ctx.command, ctx.say)
  if r.isNone or n.isNone:
    let waiting = namelessCount(st)
    if waiting > 0:
      result.add StepReport(
        text:
          fmt"{counted(waiting, ""segment"", ""segments"")} left unnamed: there is no cache directory to keep the roads in",
        kind: rkWarning,
        style: styleName"warn",
      )
    return
  let named = nameSegments(st, r.get, n.get)
  if named.named > 0:
    result.add StepReport(
      text: fmt"named {counted(named.named, ""segment"", ""segments"")}"
    )
  if named.damaged.len > 0:
    result.add StepReport(
      text:
        counted(named.damaged.len, "segment has", "segments have") &
        " a route that cannot be read (damaged data), and not named",
      kind: rkWarning,
      style: styleName"warn",
    )
  if named.left > 0:
    result.add StepReport(
      text:
        counted(named.left, "segment", "segments") &
        " left unnamed (`--no-network`; the next run that may use the network names them)",
      kind: rkWarning,
      style: styleName"warn",
    )

const segmentNamesTask* = Upkeep(
  name: "segment-names",
  needs: @["segments"],
  run: nameTheSegments,
  failed: "the segments that have no name could not be named",
) ## the names of the segments that have none

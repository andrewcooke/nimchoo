## What `segments` keeps up to date (the point `upkeep/tasks`): `segments`, the segments of the paths ridden most (after `efforts`, which a new segment is matched with, and `climbs`, which a segment must not lie along), and
## `segment-names`, the names of the segments that have none (after `segments`).  Two tasks, as for the climbs: naming may
## wait for a download (the roads) when finding them need not.

import std/[math, options, strformat, strutils]
import ../../../core/[errors, globals, line, markup]
import ../../library/ui/[style, units, vocabulary]
import ../../spine/user/session
import ../../reference/names/open
import ../../reference/roads/roads
import ../../registry/upkeep/[step, upkeep]
import ./[naming, work]

{.push raises: [].}

func segmentLines(done, total: int, found: Found): seq[Line] =
  ## The two lines that follow the work (`progressLine`, `tallyLine`).
  ##
  ##     making segments from 12 / 36 paths
  ##     segments 9 · efforts 140
  let (n, e) = (count(found.made), count(found.efforts))
  @[
    progressLine("making segments from", done, total, "path", "paths"),
    tallyLine(~"<good segments {n}>", ~"<good efforts {e}>"),
  ]

func namingLines(done, total: int, named: Named): seq[Line] =
  ## The two lines that follow the naming (`progressLine`, `tallyLine`).
  ##
  ##     naming 12 / 147 segments
  ##     named 11
  let n = count(named.named)
  @[
    progressLine("naming", done, total, "segment", "segments"),
    tallyLine(~"<good named {n}>"),
  ]

func unmadeText(unmade: array[Unmade, int]): string =
  ## "4 paths not made: 2 too short once cut, 2 along a climb".
  var whys: seq[string]
  for why, n in unmade:
    if n > 0:
      whys.add fmt"{n} {why}"
  fmt"{counted(sum(unmade), ""path"", ""paths"")} not made: " & whys.join(", ")

proc workOutSegments(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  let found = ensureSegments(
    st,
    proc(done, total: int, soFar: Found) {.closure, raises: [].} =
      ctx.show(segmentLines(done, total, soFar), false),
  )
  let tried = found.made + sum(found.unmade)
  if tried > 0:
    ctx.show(segmentLines(tried, tried, found), true)
  if tried > 0:
    let made = counted(found.made, "new segment", "new segments")
    let efforts = counted(found.efforts, "effort", "efforts")
    let paths = counted(tried, "path", "paths")
    result.add StepReport(line: ~"made <good {made}> and <good {efforts}> from {paths}")
  if sum(found.unmade) > 0:
    result.add StepReport(kind: rkDetail, line: plain(unmadeText(found.unmade)))
  if found.dropped > 0:
    let dropped = counted(found.dropped, "segment", "segments")
    result.add StepReport(
      line: ~"dropped <bad {dropped}>, no longer among the paths ridden most"
    )

const segmentsTask* = Upkeep(
  name: "segments",
  needs: @["efforts", "climbs"],
  keeps: @[
    "segment", "segment_unmade", "sector", "sector_gate_cell", "sector_name_number",
    "effort", "climb", "climb_distinct", "sector_selection",
  ], # (a sector it deletes takes with it what refers to it)
  run: workOutSegments,
  failed: "the segments of the roads ridden often could not be worked out",
) ## the segments of the paths ridden most

proc naming(
    st: Session, ctx: StepContext, only: Option[int64]
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Name the segments that have none (`only`: that one, whose new name its command says), and say what could not be.
  let r = openRoads(ctx.g, st, ctx.command, ctx.say)
  let n = openNames(ctx.g, st, ctx.command, ctx.say)
  if r.isNone or n.isNone:
    let waiting = namelessCount(st, only)
    if waiting > 0:
      let segments = counted(waiting, "segment", "segments")
      result.add StepReport(
        kind: rkWarning,
        line:
          ~"{segments} left unnamed: there is no cache directory to keep the roads in",
      )
    return
  let named = nameSegments(
    st,
    r.get,
    n.get,
    only,
    proc(done, total: int, soFar: Named) {.closure, raises: [].} =
      ctx.show(namingLines(done, total, soFar), false),
  )
  let tried = named.named + named.left + named.unreached.len + named.damaged.len
  if tried > 0:
    ctx.show(namingLines(tried, tried, named), true)
  if named.named > 0 and only.isNone:
    let segments = counted(named.named, "segment", "segments")
    result.add StepReport(line: ~"named {segments}")
  if named.damaged.len > 0:
    let segments = counted(named.damaged.len, "segment has", "segments have")
    result.add StepReport(
      kind: rkWarning,
      line: ~"{segments} a route that cannot be read (damaged data), and not named",
    )
  if named.unreached.len > 0:
    let segments = counted(named.unreached.len, "segment", "segments")
    result.add StepReport(
      kind: rkWarning,
      line: ~"{segments} left unnamed: {named.unreached[0]} (the next run tries again)",
    )
  if named.left > 0:
    let segments = counted(named.left, "segment", "segments")
    result.add StepReport(
      kind: rkWarning,
      line: ~"{segments} left unnamed (`--no-network`; the next run that may use the network names them)",
    )

proc nameTheSegments(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  naming(st, ctx, none(int64))

const segmentNamesTask* = Upkeep(
  name: "segment-names",
  needs: @["segments"],
  keeps: @["sector", "sector_name_number"],
  run: nameTheSegments,
  failed: "the segments that have no name could not be named",
) ## the names of the segments that have none

proc nameOneSegment*(
    g: Globals, st: Session, command: string, id: int64
): bool {.raises: [StoreError].} =
  ## Name the segment `id`, which has no name, as `command`: whether it could (what it could not do is said, as the task
  ## says it).
  discard runStep(
    g,
    st,
    command,
    shAll,
    segmentNamesTask.failed,
    proc(
        st: Session, ctx: StepContext
    ): seq[StepReport] {.closure, raises: [StoreError, DownloadError].} =
      naming(st, ctx, some(id)),
  )
  namelessCount(st, some(id)) == 0

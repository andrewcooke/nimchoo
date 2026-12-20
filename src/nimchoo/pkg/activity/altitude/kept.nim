## What `altitude` keeps up to date (the point `upkeep/tasks`): `terrain`, the terrain heights of every activity that
## lacks them (not only the new ones: what could not fetch a tile is caught up by the next run), and `ascent`, the ascent
## of every activity that has them and lacks it, so that the wait, and the downloads, are at the import and not at the
## first command that wants a ride's altitude or searches by its ascent.

import std/options
import ../../../core/[errors, line, markup]
import ../../library/ui/[units, vocabulary]
import ../../spine/user/session
import ../../registry/upkeep/[step, upkeep]
import ./[ascent, ensure]

{.push raises: [].}

proc storeTerrain(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Store the heights of every activity that lacks them, the line of `fillingLines` following it; say what was done and,
  ## in the style of a warning, what is left for want of a tile.
  let e = ensureTerrain(
    ctx.g,
    st.store,
    ctx.command,
    ctx.say,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(fillingLines(done, total), false),
  )
  let all = e.filled.rides + e.filled.waiting
  if all > 0:
    ctx.show(fillingLines(all, all), true)
  if e.filled.rides > 0:
    let rides = counted(e.filled.rides, "activity", "activities")
    result.add StepReport(line: ~"found the terrain heights of {rides}")
  let waiting = waitingText(e)
  if waiting.isSome:
    result.add StepReport(kind: rkWarning, line: plain(waiting.get))

const terrainTask* = Upkeep(
  name: "terrain",
  keeps: @["terrain"],
  run: storeTerrain,
  failed:
    "the terrain heights of the activities that lack them could not be stored (tried again when wanted)",
) ## the terrain heights of the activities that lack them

func ascentLines(done, total: int): seq[Line] =
  ## The line that follows the work (`progressLine`): "working out the ascent of 120 / 1,114 activities".
  @[progressLine("working out the ascent of", done, total, "activity", "activities")]

proc storeAscents(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Store the ascent of every activity that has terrain heights and lacks it, the line of `ascentLines` following it.
  let n = fillAscents(
    st.db,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(ascentLines(done, total), false),
  )
  if n > 0:
    ctx.show(ascentLines(n, n), true)
    let rides = counted(n, "activity", "activities")
    result.add StepReport(line: ~"worked out the ascent of {rides}")

const ascentTask* = Upkeep(
  name: "ascent",
  needs: @["terrain"],
  keeps: @["ride_ascent"],
  run: storeAscents,
  failed:
    "the ascent of the activities that lack it could not be stored (tried again when wanted)",
) ## the ascent of the activities that have terrain heights and lack it

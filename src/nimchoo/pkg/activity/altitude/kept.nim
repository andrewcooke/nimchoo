## What `altitude` keeps up to date (the point `upkeep/tasks`): `terrain`, the terrain heights of every activity that
## lacks them (not only the new ones: what could not fetch a tile is caught up by the next run), and `ascent`, the ascent
## of every activity that has them and lacks it, so that the wait, and the downloads, are at the import and not at the
## first command that wants a ride's altitude or searches by its ascent.

import std/options
import ../../../core/[errors, line]
import ../../library/ui/vocabulary
import ../../spine/user/session
import ../../registry/upkeep/[step, upkeep]
import ./[ascent, ensure]

{.push raises: [].}

proc storeTerrain(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Store the heights of every activity that lacks them, the line of `fillingProgress` following it; say what was done and,
  ## in the style of a warning, what is left for want of a tile.
  let e = ensureTerrain(
    ctx.g,
    st.store,
    ctx.command,
    ctx.say,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(fillingProgress(done, total)),
  )
  if e.filled.rides > 0:
    let all = e.filled.rides + e.filled.waiting
    result.add StepReport(
      line: progressLine(fillingProgress(e.filled.rides, all), true)
    )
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

func ascentProgress(n, total: int): Progress =
  ## "working out the ascent of 120/1,114 activities" (`progressLine`).
  progress(
    "working out the ascent of", "worked out the ascent of", n, total, "activity",
    "activities",
  )

proc storeAscents(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## Store the ascent of every activity that has terrain heights and lacks it, the line of `ascentProgress` following it.
  let n = fillAscents(
    st.db,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(ascentProgress(done, total)),
  )
  if n > 0:
    result.add StepReport(line: progressLine(ascentProgress(n, n), true))

const ascentTask* = Upkeep(
  name: "ascent",
  needs: @["terrain"],
  keeps: @["ride_ascent"],
  run: storeAscents,
  failed:
    "the ascent of the activities that lack it could not be stored (tried again when wanted)",
) ## the ascent of the activities that have terrain heights and lack it

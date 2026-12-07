## What `altitude` does once an import has finished (the point `importer/after`): the terrain heights of every activity
## that lacks them (not only the new ones: an import that could not fetch a tile is caught up by the next), then the ascent
## of every activity that has them and lacks it, so that the wait, and the downloads, are at the import and not at the
## first command that wants a ride's altitude or searches by its ascent.  It comes before the steps of the packages that
## use the altitude, which depend on this one.

import std/options
import ../../../core/[errors, ids, line, markup]
import ../../library/ui/units
import ../../spine/importer/after
import ../../spine/user/session
import ./[ascent, ensure]

{.push raises: [].}

proc storeTerrain(
    st: Session, ids: seq[ActivityId], ctx: AfterContext
): seq[ImportReport] {.raises: [StoreError, DownloadError].} =
  ## Store the heights of every activity that lacks them, the line of `fillingLines` following it; say what was done and,
  ## in the style of a warning, what is left for want of a tile.
  let e = ensureTerrain(
    ctx.g,
    st.store,
    "import",
    ctx.say,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(fillingLines(done, total), false),
  )
  let all = e.filled.rides + e.filled.waiting
  if all > 0:
    ctx.show(fillingLines(all, all), true)
  if e.filled.rides > 0:
    result.add ImportReport(
      text: "terrain heights for " & counted(e.filled.rides, "activity", "activities")
    )
  let waiting = waitingText(e)
  if waiting.isSome:
    result.add ImportReport(text: waiting.get, style: styleName"warn")

let storeNewTerrain* = AfterImport(
  run: storeTerrain,
  failed:
    "the terrain heights of the activities that lack them could not be stored (the next `nch import` tries again)",
) ## after an import: the terrain heights of the activities that lack them

func ascentLines(done, total: int): seq[Line] =
  ## The line that follows the work: "ascent 120 / 1,114 activities".
  let (d, t) = (count(done), count(total))
  @[~"<em ascent {d}> / {t} activities"]

proc storeAscents(
    st: Session, ids: seq[ActivityId], ctx: AfterContext
): seq[ImportReport] {.raises: [StoreError, DownloadError].} =
  ## Store the ascent of every activity that has terrain heights and lacks it, the line of `ascentLines` following it.
  let n = fillAscents(
    st.db,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(ascentLines(done, total), false),
  )
  if n > 0:
    ctx.show(ascentLines(n, n), true)
    result.add ImportReport(text: "ascent of " & counted(n, "activity", "activities"))

let storeNewAscents* = AfterImport(
  run: storeAscents,
  failed:
    "the ascent of the activities that lack it could not be stored (the next `nch import` tries again)",
) ## after an import: the ascent of the activities that have terrain heights and lack it

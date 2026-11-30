## What `altitude` does once an import has finished (the point `importer/after`): the terrain heights of every activity
## that lacks them (not only the new ones: an import that could not fetch a tile is caught up by the next), so that the
## wait, and the downloads, are at the import and not at the first command that wants a ride's altitude.  It comes before
## the steps of the packages that use the altitude, which depend on this one.

import std/[options, strformat, strutils]
import ../../core/[errors, ids, line, markup]
import ../download/handle
import ../importer/after
import ../user/session
import ../ui/units
import ./[fill, terraintiles]

{.push raises: [].}

func fillingLines(done, total: int): seq[Line] =
  ## The line that follows the work, as the import's do: "terrain 120 / 1,114 activities".
  let (d, t) = (count(done), count(total))
  @[~"<em terrain {d}> / {t} activities"]

proc storeTerrain(
    st: Session, ids: seq[ActivityId], ctx: AfterContext
): seq[ImportReport] {.raises: [StoreError, DownloadError].} =
  ## Store the heights of every activity that lacks them, the line of `fillingLines` following it; say what was done and,
  ## in the style of a warning, what is left for want of a tile.
  let dl = openDownloads(ctx.g, "import", ctx.say)
  if dl.isNone:
    raise (ref DownloadError)(
      msg: "there is no cache directory to keep the terrain tiles in"
    )
  var terrain = newTerrain(dl.get)
  let filled = fillTerrain(
    st.store,
    terrain,
    proc(done, total: int) {.closure, raises: [].} =
      ctx.show(fillingLines(done, total), false),
  )
  if filled.rides + filled.waiting > 0:
    ctx.show(
      fillingLines(filled.rides + filled.waiting, filled.rides + filled.waiting), true
    )
  if filled.rides > 0:
    result.add ImportReport(
      text: "terrain heights for " & counted(filled.rides, "activity", "activities")
    )
  if filled.waiting > 0:
    let why = terrain.couldNot("the terrain of " & filled.missing.join(", ")).msg
    let waiting = counted(filled.waiting, "activity", "activities")
    result.add ImportReport(
      text: fmt"no terrain yet for {waiting}: {why} (tried again when wanted)",
      style: styleName"warn",
    )

let storeNewTerrain* = AfterImport(
  run: storeTerrain,
  failed:
    "the terrain heights of the new activities could not be stored (the next `nch import` tries again)",
) ## after an import: the terrain heights of the activities that lack them

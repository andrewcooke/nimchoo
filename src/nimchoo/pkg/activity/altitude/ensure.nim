## The way into the terrain heights for a command: `ensureTerrain(g, st, ...)` stores the heights of every activity that
## lacks them, fetching the tiles (`download/handle`: the cache, `--no-network`, the downloads told in the log and on the
## screen).  Called by the task `terrain` (`kept.nim`, the point `upkeep/tasks`), which the import runs and whatever
## works out from a ride's altitude asks for first (the climbs), so that a command needs to know nothing of tiles or
## downloads.  What it says is made here too: the line that
## follows the work, and the warning for rides left without.

import std/[options, strformat, strutils]
import ../../../core/[errors, globals, line]
import ../../library/ui/[units, vocabulary]
import ../../resource/db/store
import ../../resource/download/handle
import ./[fill, terraintiles]

{.push raises: [].}

type Ensured* = object ## What `ensureTerrain` did.
  filled*: Filled
  why*: Option[string]
    ## why rides were left without (the tiles, and what went wrong); none when none were

func fillingLines*(done, total: int): seq[Line] =
  ## The line that follows the work (`progressLine`): "finding the terrain heights of 120 / 1,114 activities".
  @[
    progressLine(
      "finding the terrain heights of", done, total, "activity", "activities"
    )
  ]

func waitingText*(e: Ensured): Option[string] =
  ## The warning for the rides left without heights: "no terrain yet for 3 activities: cannot get ... (tried again when
  ## wanted)"; none if none were.
  if e.why.isNone:
    return none(string)
  let waiting = counted(e.filled.waiting, "activity", "activities")
  some(fmt"no terrain yet for {waiting}: {e.why.get} (tried again when wanted)")

proc ensureTerrain*(
    g: Globals,
    st: Store,
    command: string,
    say: proc(line: Line) {.closure, raises: [].},
    progress: proc(done, total: int) {.closure, raises: [].} = nil,
): Ensured {.raises: [StoreError, DownloadError].} =
  ## Store the heights of every activity that lacks them and whose tiles can be had, as `command` (the name the log uses);
  ## `say` is where the downloads are told, `progress` is told after each activity.  With no cache directory to keep the
  ## tiles in, every activity that lacks them waits, as offline.
  let lack = lacking(st)
  if lack.len == 0:
    return
  let dl = openDownloads(g, command, say)
  if dl.isNone:
    return Ensured(
      filled: Filled(waiting: lack.len),
      why: some("there is no cache directory to keep the terrain tiles in"),
    )
  var terrain = newTerrain(dl.get)
  result.filled = fillTerrain(st, terrain, progress)
  if result.filled.waiting > 0:
    result.why =
      some(terrain.couldNot("the terrain of " & result.filled.missing.join(", ")).msg)

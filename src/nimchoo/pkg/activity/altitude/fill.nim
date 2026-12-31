## Storing the terrain heights of the activities that lack them: every activity with positions and no row in `terrain`
## (all users together), each in a transaction of its own.  Done after an import (`ensure.nim`) and before anything
## that needs a ride's altitude works it out, so a database made before this, or an import that could not fetch a tile,
## is caught up.  A ride whose tiles cannot all be had is left without (never a failure stored); it is looked at again
## the next time.

import std/options
import ../../../core/[errors, ids]
import ../../library/readings/readings
import ../../resource/db/[statement, store]
import ../../spine/series/stored as series
import ./[stored, terraintiles]

{.push raises: [].}

type Filled* = object ## What `fillTerrain` did.
  rides*: int ## given their heights
  waiting*: int ## left without, for want of a tile
  missing*: seq[string] ## the tiles that could not be had

proc lacking*(st: Store): seq[ActivityId] {.raises: [StoreError].} =
  ## The activities with positions and no terrain heights, in the order of their ids.
  st.db.query(
    ActivityId,
    "select t.activity_id from series t left join terrain h on h.activity_id = t.activity_id " &
      "where t.reading = 'position' and h.activity_id is null order by t.activity_id",
  )

proc fillTerrain*(
    st: Store,
    terrain: var Terrain,
    progress: proc(done, total: int) {.closure, raises: [].} = nil,
): Filled {.raises: [StoreError].} =
  ## Store the heights of every activity that lacks them and whose tiles can be had (`progress` is told after each).
  let todo = lacking(st)
  for k, id in todo:
    let positions = readPositions(st.db, id)
    doAssert positions.len > 0,
      "a position series has positions (it is written only then: series/step.nim)"
    var have = true
    for c in positions:
      have = have and terrain.load(c.lat, c.lon) # (a lookup once the tile is read)
    if have:
      var heights: seq[Sample]
      for c in positions:
        let h = terrain.elevation(c.lat, c.lon)
        if h.isSome:
          heights.add (c.t, h.get)
      st.writing:
        writeHeights(st.db, id, positions[0].t, heights)
      inc result.rides
    else:
      inc result.waiting
    if progress != nil:
      progress(k + 1, todo.len)
  result.missing = terrain.missing()

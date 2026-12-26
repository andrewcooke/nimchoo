## The terrain heights of an activity as the database holds them, a row of `terrain` each: the times of the positions
## that have a height, as gaps (`bytes/leb128.putGaps`), and the heights in decimetres, each as the change from the one
## before (the first from 0), zigzagged into LEB128: about a byte a height, since the ground changes slowly, and with no
## lower limit (over the sea a tile gives the seabed).  Written once, and never changed.

import std/[math, options, strformat]
import ../../../core/[errors, ids]
import ../../library/bytes/leb128
import ../../library/time/time
import ../../resource/db/[statement, store]

{.push raises: [].}

type
  Height* = tuple[t: UnixTime, metres: float]
    ## the ground's height at a position, by the position's time

  Packed* = object ## What a row of `terrain` holds.
    start*: UnixTime
      ## the time of the first position (of the activity's, when none has a height)
    count*: int
    gaps*, heights*: string

const step = 0.1 ## metres a stored unit

func pack*(start: UnixTime, heights: openArray[Height]): Packed =
  ## The heights, in time order, of an activity whose first position is at `start` (it is the start when none has a
  ## height).
  result.count = heights.len
  result.start =
    if heights.len > 0:
      heights[0].t
    else:
      start
  var times = newSeqOfCap[int64](heights.len)
  var before = 0'i64
  for h in heights:
    times.add int64(h.t)
    let v = int64(round(h.metres / step))
    result.heights.putUleb zigzag(v - before)
    before = v
  result.gaps = putGaps(times)

func unpack*(p: Packed): seq[Height] {.raises: [StoreError].} =
  ## The heights back.  A StoreError if the arrays do not hold the count the row says, exactly.
  template broken() =
    raiseStore(
      fmt"the terrain arrays of an activity do not hold the {p.count} heights their row says"
    )

  let times = getGaps(p.gaps, int64(p.start), p.count)
  if times.isNone:
    broken()
  var
    at = 0
    v = 0'i64
  for t in times.get:
    let change = getUleb(p.heights, at)
    # (a height is far inside int32 in decimetres; a change larger than that is not one the code wrote)
    if change.isNone or change.get > uint64(high(int32)):
      broken()
    v += unzigzag(change.get)
    result.add (UnixTime(t), float(v) * step)
  if at != p.heights.len:
    broken()

proc writeHeights*(
    db: DbConn, id: ActivityId, start: UnixTime, heights: openArray[Height]
) {.raises: [StoreError].} =
  ## Store the heights of an activity, unless they are there already (another `nch` catching up at the same time made
  ## the same: they come from the same tiles).
  let p = pack(start, heights)
  let st = prepareStmt(
    db,
    "insert into terrain(activity_id, start_epoch, n_heights, gaps_s, heights_dm) values (?, ?, ?, ?, ?) " &
      "on conflict (activity_id) do nothing",
  )
  st.bindInt(1, id)
  st.bindInt(2, int64(p.start))
  st.bindInt(3, p.count)
  st.bindBlob(4, p.gaps)
  st.bindBlob(5, p.heights)
  st.run()

proc readHeights*(
    db: DbConn, id: ActivityId
): Option[seq[Height]] {.raises: [StoreError].} =
  ## The heights of an activity's positions, in time order; none if they have not been stored (yet).
  let st = prepareStmt(
    db,
    "select start_epoch, n_heights, gaps_s, heights_dm from terrain where activity_id = ?",
  )
  st.bindInt(1, id)
  if not st.nextRow():
    return none(seq[Height])
  var start, count: int64
  st.readCol(0, start)
  st.readCol(1, count)
  some(
    unpack(
      Packed(
        start: UnixTime(start),
        count: int(count),
        gaps: st.blobAt(2),
        heights: st.blobAt(3),
      )
    )
  )

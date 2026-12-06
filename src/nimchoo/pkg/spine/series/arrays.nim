## A series of an activity as arrays, for storage.  The times: each the gap in seconds from the reading before (the first
## from the start, so 0), as unsigned LEB128 (`bytes/leb128.putGaps`): a byte a reading, as long as the gaps are under two
## minutes, whether the device records every second or only when something changes ("smart recording": gaps of 2 to 10
## s).  The values: little-endian float64s, `width` a time (a position is two).  Pure.

import std/[options, strformat]
import ../../../core/errors
import ../../library/bytes/[bytes, leb128]
import ../../library/time/time

{.push raises: [].}

type Arrays* = object ## What a row of `series` holds.
  start*: UnixTime ## the time of the first reading
  count*: int
  gaps*, values*: string ## binary: `count` gaps and `count` times `width` values

func pack*(times: openArray[UnixTime], values: openArray[float], width = 1): Arrays =
  ## The times in order, one a second at most, and `width` values for each.
  doAssert values.len == width * times.len, "values for each time"
  result.count = times.len
  if times.len == 0:
    return
  result.start = times[0]
  var ts = newSeqOfCap[int64](times.len)
  for t in times:
    ts.add int64(t)
  result.gaps = putGaps(ts)
  for v in values:
    result.values.addUint(8, cast[uint64](v))

func unpack*(
    a: Arrays, width = 1, what = "series"
): tuple[times: seq[UnixTime], values: seq[float]] {.raises: [StoreError].} =
  ## The times and the values back.  A StoreError if the arrays do not hold the count of readings the row says, exactly.
  let times = getGaps(a.gaps, int64(a.start), a.count)
  if times.isNone or a.values.len != 8 * width * a.count:
    raiseStore(
      fmt"the {what} arrays of an activity do not hold the readings their count says"
    )
  for t in times.get:
    result.times.add UnixTime(t)
  for i in 0 ..< width * a.count:
    result.values.add cast[float](a.values.getUint(8 * i, 8))

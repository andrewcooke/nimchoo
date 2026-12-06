## The route of an activity as well-known binary (WKB, the OGC standard form), for SpatiaLite: a
## MULTILINESTRING with one part for each stretch of riding, in time order.  Pure: the importer hands
## the bytes to the database (`GeomFromWKB`).
##
## (Binary, not text: SpatiaLite takes 20 ms to read the routes of 166 activities in this form and
## 1.9 s to read them as text.)

import std/options
import ../../library/bytes/bytes
import ../../library/ride/[activity, coord]
import ../../library/time/time

{.push raises: [].}

const
  littleEndianFlag = 1'u64
  lineString = 2'u64
  multiLineString = 5'u64

func routeWkb*(a: ActivityData): Option[string] =
  ## The WKB of the route (as bytes in a string), a part for each stretch of riding, or none if no stretch has two points
  ## (a line needs two).  Each coordinate is in the stretch whose interval holds its time (`ride/finish.nim` makes sure there is
  ## exactly one).  Points are longitude, latitude.
  var parts: seq[(int, int)] # (index of the first coordinate, how many) of each stretch
  var k = 0 # coords are in time order, stretches too
  for g in a.stretches:
    var first = -1
    var n = 0
    while k < a.coords.len and a.coords[k].t <= g.endT:
      if a.coords[k].t >= g.startT:
        if first < 0:
          first = k
        inc n
      inc k
    if n >= 2:
      parts.add (first, n)
  if parts.len == 0:
    return none(string)
  var buf = ""
  buf.addUint(1, littleEndianFlag)
  buf.addUint(4, multiLineString)
  buf.addUint(4, uint64(parts.len))
  for (first, n) in parts:
    buf.addUint(1, littleEndianFlag)
    buf.addUint(4, lineString)
    buf.addUint(4, uint64(n))
    for i in first ..< first + n:
      buf.addUint(8, cast[uint64](a.coords[i].lon))
      buf.addUint(8, cast[uint64](a.coords[i].lat))
  some(buf)

func get32(buf: string, pos: var int): uint64 =
  result = buf.getUint(pos, 4)
  pos += 4

func getDouble(buf: string, pos: var int): float =
  result = cast[float](buf.getUint(pos, 8))
  pos += 8

func routeParts*(wkb: string): seq[tuple[lons, lats: seq[float]]] =
  ## The parts of a route in WKB, one for each stretch, in order (the inverse of `routeWkb`, little-endian, as SpatiaLite
  ## gives it).  Nothing for anything else; the parts read before bytes that are too short.
  if wkb.len < 9 or ord(wkb[0]) != int(littleEndianFlag):
    return
  var pos = 1
  let kind = get32(wkb, pos)
  var parts = 1
  if kind == multiLineString:
    parts = int(get32(wkb, pos))
  elif kind != lineString:
    return
  for _ in 0 ..< parts:
    if kind == multiLineString:
      if pos + 9 > wkb.len or ord(wkb[pos]) != int(littleEndianFlag):
        return
      pos += 1
      if get32(wkb, pos) != lineString:
        return
    if pos + 4 > wkb.len:
      return
    let n = int(get32(wkb, pos))
    if pos + 16 * n > wkb.len:
      return
    var part: tuple[lons, lats: seq[float]]
    for _ in 0 ..< n:
      part.lons.add getDouble(wkb, pos)
      part.lats.add getDouble(wkb, pos)
    result.add part

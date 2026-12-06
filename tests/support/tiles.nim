## Made-up terrain tiles: the bytes of a whole tile (3601 × 3601 big-endian 16-bit metres, row 0 at the north edge) from
## a function of the row and the column, and a network that serves them gzipped as the Terrain Tiles bucket would.

import std/[options, tables]
import zippy
import nimchoo/pkg/resource/download/[fetch, sources]
import nimchoo/pkg/activity/altitude/terraintiles

proc tileOf*(height: proc(row, col: int): int): string =
  ## The inflated bytes of a tile whose sample at (row, col) is `height(row, col)` (-32768: a void).
  result = newString(tileBytes)
  var at = 0
  for row in 0 ..< side:
    for col in 0 ..< side:
      let v = cast[uint16](int16(height(row, col)))
      result[at] = char(v shr 8)
      result[at + 1] = char(v and 0xff)
      at += 2

proc flatTile*(metres: int): string =
  ## A tile the same height everywhere.
  tileOf(
    proc(row, col: int): int =
      metres
  )

type TileNet* = ref object
  tiles*: Table[string, string] ## by name ("N00/N00E000"), the inflated bytes
  gets*: seq[string]

proc envOf*(net: TileNet): Env =
  ## A network that has the tiles of `net` (gzipped) and nothing else.
  result.fetcher.head = proc(url: string): Option[int64] {.closure, raises: [].} =
    none(int64)
  result.fetcher.get = proc(url: string): FetchResult {.closure, raises: [].} =
    net.gets.add url
    for name, raw in net.tiles:
      if url == urlFor(terrainTile, name):
        try:
          return
            FetchResult(ok: true, status: 200, body: compress(raw, BestSpeed, dfGzip))
        except CatchableError:
          return FetchResult(ok: false, message: "cannot gzip the tile")
    FetchResult(ok: false, status: 404, message: "the server said 404")
  result.freeBytes = proc(dir: string): Option[int64] {.closure, raises: [].} =
    none(int64)

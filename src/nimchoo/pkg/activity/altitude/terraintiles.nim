## The height of the ground from AWS's Terrain Tiles (`download/sources.terrainTile`; dev/terrain.md, decision 3): all
## that is the source's own is here, and the rest of the package asks only `load` and `elevation`.  Another source would be
## another file of the same shape.
##
## A tile is one degree square, named by its south-west corner (`S34W071`: latitudes -34 to -33, longitudes -71 to -70)
## and kept in a directory of its latitude (`S34/`), as on the server: 3601 × 3601 heights, big-endian 16-bit metres, row
## 0 at the north edge and column 0 at the west, so that neighbouring tiles share their edges; -32768 is no height (a
## void).  Over the sea a tile gives the depth of the seabed.  A height between the samples is interpolated bilinearly
## from the four round it, and is none if any of the four is a void.
##
## The tiles a run needs are fetched (`download/handle`), inflated and kept in memory (26 MB each) for as long as the
## `Terrain` is; one that cannot be had is not asked for again in the run.

import std/[math, options, strformat, tables]
import ../../../core/errors
import ../../library/bytes/bytes
import ../../library/zip/[gzipbytes, zipbytes]
import ../../resource/download/[fetch, handle, sources]

{.push raises: [].}

const
  side* = 3601 ## samples along each edge of a tile
  perDegree = side - 1
  tileBytes* = side * side * 2 ## the size of an inflated tile
  void = -32768

type
  Tile* = object ## The heights of one tile.
    south*, west*: int ## its south-west corner, in degrees
    raw: string ## `tileBytes` bytes, as the file has them

  Corner = tuple[south, west: int]

  Terrain* = object
    ## The tiles of a run: those read so far, by their south-west corners (none for one that could not be had; a `ref`,
    ## so that looking one up does not copy its 26 MB), and where they come from.
    dl: Downloads
    tiles: Table[Corner, Option[ref Tile]]

func corner(lat, lon: float): Corner =
  (int(floor(lat)), int(floor(lon)))

func nameOf(south, west: int): string =
  ## "S34/S34W071": the tile's directory and name.
  let ns = if south < 0: "S" else: "N"
  let ew = if west < 0: "W" else: "E"
  let lat = fmt"{ns}{abs(south):02}"
  fmt"{lat}/{lat}{ew}{abs(west):03}"

func tileName*(lat, lon: float): string =
  ## The tile that holds a position (degrees), as the source names it: "S34/S34W071".
  let (s, w) = corner(lat, lon)
  nameOf(s, w)

func readTile*(raw: string, south, west: int): Tile {.raises: [TerrainError].} =
  ## The tile from its inflated bytes.  A TerrainError if they are not `tileBytes` long.
  if raw.len != tileBytes:
    raiseTerrain(
      fmt"the terrain tile {nameOf(south, west)} has {raw.len} bytes, not {tileBytes}"
    )
  Tile(south: south, west: west, raw: raw)

func sample(t: Tile, row, col: int): Option[float] =
  let v = int(t.raw.getInt(2 * (row * side + col), 2, bigEndian))
  if v == void:
    none(float)
  else:
    some(float(v))

func heightAt*(t: Tile, lat, lon: float): Option[float] =
  ## The height at a position in the tile (metres), from the four samples round it; none if any is a void.
  doAssert corner(lat, lon) == (t.south, t.west), "the position is in the tile"
  let y = (float(t.south + 1) - lat) * perDegree # rows from the north edge
  let x = (lon - float(t.west)) * perDegree # columns from the west edge
  let r = min(int(floor(y)), perDegree - 1)
  let c = min(int(floor(x)), perDegree - 1)
  let (fy, fx) = (y - float(r), x - float(c))
  let (a, b, d, e) =
    (t.sample(r, c), t.sample(r, c + 1), t.sample(r + 1, c), t.sample(r + 1, c + 1))
  if a.isNone or b.isNone or d.isNone or e.isNone:
    return none(float)
  let north = a.get + fx * (b.get - a.get)
  let south = d.get + fx * (e.get - d.get)
  some(north + fy * (south - north))

func newTerrain*(dl: Downloads): Terrain =
  ## The terrain of a run, fetching what it needs with `dl`.
  Terrain(dl: dl)

proc readFrom(t: Terrain, path, name: string, south, west: int): Option[ref Tile] =
  ## The tile in the file `path`; none, said and the file deleted (so that it is fetched again), if it cannot be read.
  let url = urlFor(terrainTile, name)
  t.dl.sink(
    DownloadEvent(
      kind: deReading,
      source: terrainTile.name,
      url: url,
      label: labelFor(terrainTile, name),
    )
  )
  defer:
    t.dl.sink(DownloadEvent(kind: deFinished, source: terrainTile.name))
  try:
    let tile = new(Tile)
    tile[] =
      readTile(readGzip(readFile(path), tileBytes, t.dl.env.inflater), south, west)
    some(tile)
  except ZipError, TerrainError, IOError, OSError:
    t.dl.refuse(
      terrainTile,
      "the file cannot be read (" & getCurrentExceptionMsg() & ")",
      path,
      name,
    )
    none(ref Tile)

proc load*(t: var Terrain, lat, lon: float): bool =
  ## Whether the tile of a position is to be had: read already, or fetched and read now.  One that cannot be had (said to
  ## the downloads' sink) is not tried again by this `Terrain`.
  let c = corner(lat, lon)
  if c notin t.tiles:
    let name = nameOf(c.south, c.west)
    let path = t.dl.fetched(terrainTile, name)
    t.tiles[c] =
      if path.isSome:
        t.readFrom(path.get, name, c.south, c.west)
      else:
        none(ref Tile)
  t.tiles.getOrDefault(c).isSome

func elevation*(t: Terrain, lat, lon: float): Option[float] =
  ## The height of the ground at a position (metres); none for a void.  Its tile must have been loaded (`load`).
  let tile = t.tiles.getOrDefault(corner(lat, lon))
  doAssert tile.isSome, "the tile was loaded"
  tile.get[].heightAt(lat, lon)

func missing*(t: Terrain): seq[string] =
  ## The tiles that could not be had.
  for c, tile in t.tiles:
    if tile.isNone:
      result.add nameOf(c.south, c.west)

proc couldNot*(t: Terrain, what: string): ref DownloadError =
  ## The error for what could not be done for want of a tile (`download/handle.couldNot`).
  t.dl.couldNot(what)

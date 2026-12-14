import std/[math, options, os, strutils, tables, unittest]
import nimchoo/core/errors
import nimchoo/pkg/resource/download/[fetch, handle, sources]
import nimchoo/pkg/activity/altitude/terraintiles
import ../../support/[shims, tiles]

let sloped = tileOf(
  proc(row, col: int): int =
    row + 2 * col
) ## a plane: interpolation is exact on it

proc fresh(name: string): string =
  result = getTempDir() / "nch-test-terrain" / name
  removeDir(result)

suite "terrain tiles":
  test "a position's tile is named by its south-west corner, in each hemisphere":
    proc named(lat, lon: float): string =
      ## the name of the tile asked for (none can be had: it is listed as missing)
      var terrain = newTerrain(newDownloads(fresh("named"), envOf(TileNet()), silent()))
      discard terrain.load(lat, lon)
      terrain.missing()[0]

    check named(-33.4, -70.6) == "S34/S34W071"
    check named(51.5, -0.1) == "N51/N51W001"
    check named(-12.0, 130.9) == "S12/S12E130"
      # (on an edge: the tile to its north and east)
    check named(0.0, 0.0) == "N00/N00E000"
    check named(-0.5, 179.5) == "S01/S01E179"

  test "a file of the wrong size is a TerrainError":
    expect TerrainError:
      discard readTile("too short", -34, -71)
    expect TerrainError:
      discard readTile(sloped & "x", -34, -71)

  test "heights are interpolated between the samples, to the edges and corners":
    let t = readTile(sloped, -34, -71)
    # row 0 is the north edge (-33), column 0 the west (-71)
    check t.heightAt(-33.0 - 1e-12, -71.0).get.round(6) == 0.0
      # (just inside the north-west corner)
    check t.heightAt(-34.0, -71.0).get.round(6) == 3600.0 # south-west: row 3600
    check t.heightAt(-34.0, -70.0 - 1e-12).get.round(6) == 3600.0 + 7200.0
      # south-east, just inside
    let (r, c) = (1234.25, 987.5) # between samples
    let lat = -33.0 - r / 3600.0
    let lon = -71.0 + c / 3600.0
    check abs(t.heightAt(lat, lon).get - (r + 2 * c)) < 1e-6

  test "a void among the four samples round a position gives no height":
    let holed = readTile(
      tileOf(
        proc(row, col: int): int =
          (if row == 10 and col == 10: -32768 else: 500)
      ),
      0,
      0,
    )
    let at = proc(row, col: float): Option[float] =
      holed.heightAt(1.0 - row / 3600.0, col / 3600.0)
    check at(9.5, 9.5).isNone
    check at(10.5, 10.5).isNone
    check at(10.0, 10.0).isNone
    check at(11.5, 11.5) == some(500.0)
    check at(8.5, 10.0) == some(500.0)

  test "tiles are fetched once, read, and kept for the run":
    let net = TileNet()
    net.tiles["S34/S34W071"] = sloped
    let dir = fresh("fetched")
    var terrain = newTerrain(newDownloads(dir, envOf(net), silent()))
    check terrain.load(-33.5, -70.5)
    check terrain.load(-33.6, -70.4)
    check net.gets.len == 1
    check fileExists(dir / "terrain" / "S34" / "S34W071.hgt.gz")
    check abs(terrain.elevation(-33.5, -70.5).get - (1800.0 + 2 * 1800.0)) < 1e-6
    check terrain.missing().len == 0

  test "a tile that cannot be had is said, not asked for again, and listed":
    let net = TileNet()
    var terrain = newTerrain(newDownloads(fresh("missing"), envOf(net), silent()))
    check not terrain.load(10.5, 10.5)
    check not terrain.load(10.6, 10.6)
    check net.gets.len == 1
    check terrain.missing() == @["N10/N10E010"]
    check "404" in terrain.couldNot("the terrain").msg

  test "offline, only the tiles in the cache are used":
    let net = TileNet()
    net.tiles["N00/N00E000"] = flatTile(7)
    let dir = fresh("offline")
    var online = newTerrain(newDownloads(dir, envOf(net), silent()))
    check online.load(0.5, 0.5)
    var dl = newDownloads(dir, envOf(net), silent())
    dl.offline = true
    var offline = newTerrain(dl)
    check offline.load(0.5, 0.5)
    check offline.elevation(0.5, 0.5) == some(7.0)
    check not offline.load(-0.5, 0.5)
    check net.gets.len == 1
    check offline.couldNot("the terrain") of OfflineError

  test "a tile in the cache that cannot be read is deleted, so that it is fetched again":
    let dir = fresh("damaged")
    let path = sourceDir(dir, terrainTile) / fileFor(terrainTile, "N00/N00E000")
    createDir(path.parentDir)
    writeFile(path, "\x1f\x8bnot really")
    var terrain = newTerrain(newDownloads(dir, envOf(TileNet()), silent()))
    check not terrain.load(0.5, 0.5)
    check not fileExists(path)

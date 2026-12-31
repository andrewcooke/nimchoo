import std/[options, os, tables, unittest]
import nimchoo/core/[errors, ids]
import nimchoo/pkg/resource/download/handle
import nimchoo/pkg/spine/series/stored as series
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/altitude/[blend, fill, stored, terraintiles]
import ../../support/[climbdata, shims, tiles]

proc terrainOf(net: TileNet, name: string): Terrain =
  let dir = getTempDir() / "nch-test-terrain-fill" / name
  removeDir(dir)
  newTerrain(newDownloads(dir, envOf(net), silent()))

suite "terrain heights filled":
  test "every activity with a track gets the heights of its positions, once":
    let s = fresh("terrain-fill")
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0), withTerrain = false)
      # (from 500 m west of 0°: two tiles)
    s.addRide(
      "default",
      "b",
      50_000,
      5.0,
      eastbound(5.0),
      withAltitude = false,
      withTerrain = false,
    )
    let net = TileNet()
    net.tiles["N00/N00W001"] = flatTile(130)
    net.tiles["N00/N00E000"] = flatTile(130)
    var terrain = terrainOf(net, "all")
    var told: seq[(int, int)]
    let progress = proc(done, total: int) {.closure, raises: [].} =
      told.add((done, total))
    let filled = fillTerrain(s.store, terrain, progress)
    check filled.rides == 2 and filled.waiting == 0 and filled.missing.len == 0
    check told == @[(1, 2), (2, 2)]
    check readHeights(s.db, ActivityId(1)).get.len == eastbound(5.0).len
    check lacking(s.store).len == 0
    check fillTerrain(s.store, terrain).rides == 0
    # the ride without the device's altitude takes the terrain's
    let bare = ActivityId(2)
    for p in rideProfiles(s.db, bare, readTrack(s.db, bare)).get:
      for metres in p.elev:
        check abs(metres - 130.0) < 1e-9

  test "another nch filling the same rides meanwhile does not stop this one":
    let s = fresh("terrain-fill-two")
    for (name, start) in [("a", 1000), ("b", 50_000), ("c", 100_000)]:
      s.addRide("default", name, start, 5.0, eastbound(5.0), withTerrain = false)
    let net = TileNet()
    net.tiles["N00/N00W001"] = flatTile(130)
    net.tiles["N00/N00E000"] = flatTile(130)
    var terrain = terrainOf(net, "two")
    let other = s.another()
    defer:
      other.close()
    var otherTerrain = terrainOf(net, "two-other")
    var otherFilled = 0
    let progress = proc(done, total: int) {.closure, raises: [].} =
      if done == 1:
        # (after the first ride, the other does the rest: this one read them as to do)
        try:
          otherFilled = fillTerrain(other.store, otherTerrain).rides
        except StoreError:
          discard
    let filled = fillTerrain(s.store, terrain, progress)
    check otherFilled == 2 and filled.rides == 3 and lacking(s.store).len == 0
    for id in 1 .. 3:
      check readHeights(s.db, ActivityId(id)).get.len == eastbound(5.0).len

  test "a ride whose tile cannot be had waits, and is filled when it can be":
    let s = fresh("terrain-fill-waits")
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0), withTerrain = false)
    let net = TileNet()
    net.tiles["N00/N00E000"] = flatTile(130)
    var first = terrainOf(net, "waits")
    let filled = fillTerrain(s.store, first)
    check filled.rides == 0 and filled.waiting == 1
    check filled.missing == @["N00/N00W001"]
    check readHeights(s.db, ActivityId(1)).isNone
    net.tiles["N00/N00W001"] = flatTile(130)
    var second = terrainOf(net, "waits-again")
    check fillTerrain(s.store, second).rides == 1
    check readHeights(s.db, ActivityId(1)).isSome

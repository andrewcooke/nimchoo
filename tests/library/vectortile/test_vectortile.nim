## The vector tile reader (library/vectortile): tiles made by hand (support/tilemake), and the place of a tile's points.

import std/[math, options, sequtils, unittest]
import nimchoo/core/errors
import nimchoo/pkg/library/vectortile/vectortile
import ../../support/tilemake

suite "vector tiles: reading":
  test "only the layers asked for are read, with their features' values and lines":
    let layers = readTile(roadsTile(), ["transportation_name"])
    check layers.mapIt(it.name) == @["transportation_name"]
    let roads = layers[0]
    check roads.extent == 4096 and roads.features.len == 2
    let first = roads.features[0]
    check first.kind == gkLine
    check first.text("name") == some("Avenida Holanda")
    check first.text("class") == some("secondary")
    check first.text("ref").isNone
    check first.parts ==
      @[@[(0'i32, 0'i32), (4096'i32, 0'i32), (4200'i32, 100'i32)]]
        # (a point may lie outside the tile, in the buffer round it)
    check roads.features[1].parts == @[@[(100'i32, -50'i32), (100'i32, 4100'i32)]]

  test "a ring is closed, and a tile asked for nothing it has gives nothing":
    let buildings = readTile(roadsTile(), ["building"])[0]
    check buildings.features[0].kind == gkPolygon
    check buildings.features[0].parts ==
      @[@[(10'i32, 10'i32), (20'i32, 10'i32), (20'i32, 20'i32), (10'i32, 10'i32)]]
    check buildings.features[0].values[0].value.kind == vkWhole
    check readTile(roadsTile(), ["water"]).len == 0
    check readTile("", ["water"]).len == 0

  test "each kind of value is read":
    var double = $char(3 shl 3 or 1) # (a fixed 64-bit field: number 3, wire 1)
    for b in [0'u8, 0, 0, 0, 0, 0, 0xF8, 0x3F]: # 1.5
      double.add char(b)
    let values =
      @[textValue("a"), varintField(4, 7), varintField(6, 5), varintField(7, 1), double]
    let tile = tileBytes(
      @[
        layerBytes(
          "roads",
          @["t", "i", "s", "b", "d"],
          values,
          @[
            TileFeature(
              kind: 2,
              tags: @[0, 0, 1, 1, 2, 2, 3, 3, 4, 4],
              geometry: line([(0, 0), (1, 1)]),
            )
          ],
        )
      ]
    )
    let got = readTile(tile, ["roads"])[0].features[0].values
    check got[0].value.kind == vkText and got[0].value.text == "a"
    check got[1].value.kind == vkWhole and got[1].value.whole == 7
    check got[2].value.kind == vkWhole and got[2].value.whole == -3 # (zigzagged)
    check got[3].value.kind == vkTruth and got[3].value.truth
    check got[4].value.kind == vkNumber and got[4].value.number == 1.5

  test "a tile that cannot be read is a VectorTileError":
    let good = roadsTile()
    for bad in [
      good[0 ..< good.len - 3], # cut short
      "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff", # a number too long
      "\x1f", # a field of a kind the format does not have
      tileBytes(
        @[
          layerBytes(
            "roads",
            @["name"],
            @[textValue("x")],
            @[TileFeature(kind: 2, tags: @[0, 5], geometry: line([(0, 0), (1, 1)]))],
          )
        ]
      ), # a value the layer does not have
      tileBytes(
        @[
          layerBytes(
            "roads", @[], @[], @[TileFeature(kind: 2, geometry: @[command(2, 1), 2, 2])]
          )
        ]
      ), # a line before a move
      tileBytes(
        @[
          layerBytes(
            "roads", @[], @[], @[TileFeature(kind: 2, geometry: @[command(1, 3), 2, 2])]
          )
        ]
      ), # more points than there are
      tileBytes(
        @[
          layerBytes(
            "roads", @[], @[], @[TileFeature(kind: 2, geometry: @[command(1, 1), 2, 2])]
          )
        ]
      ), # a line of one point
      tileBytes(@[layerBytes("roads", @[], @[], @[], extent = 0)]), # no extent
    ]:
      expect VectorTileError:
        discard readTile(bad, ["roads", "transportation_name"])

suite "vector tiles: where a point is":
  test "the corners of a tile, and the tile that holds a place":
    # the tile of central Paris that the source was tried on
    check tileOf(14, 2.3081, 48.8697) == (8297, 5635)
    let nw = lonLat(14, 8297, 5635, 4096, (0'i32, 0'i32))
    let se = lonLat(14, 8297, 5635, 4096, (4096'i32, 4096'i32))
    check nw.lon < 2.3081 and 2.3081 < se.lon and se.lat < 48.8697 and 48.8697 < nw.lat
    check tileOf(14, nw.lon + 1e-9, nw.lat - 1e-9) == (8297, 5635)
    check abs(se.lon - nw.lon - 360.0 / 16384.0) < 1e-12
    check tileOf(0, 0.0, 0.0) == (0, 0)
    check tileOf(2, -180.0, 89.9) == (0, 0) and tileOf(2, 179.9, -89.9) == (3, 3)
    check abs(lonLat(1, 1, 1, 4096, (0'i32, 0'i32)).lat) < 1e-9

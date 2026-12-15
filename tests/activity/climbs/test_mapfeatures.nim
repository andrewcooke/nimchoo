## The climbs as GeoJSON features (climbs/mapfeatures.nim).

import std/[json, options, unittest]
import nimchoo/pkg/activity/climbs/mapfeatures

const line = """{"type":"LineString","coordinates":[[1,2],[3,4]]}"""

suite "climbs features":
  test "a climb has its name, category and facts, and no look":
    let f = parseJson(
      climbFeature(
        Climb(
          id: 70,
          name: "Farellones₁",
          category: some("HC"),
          lengthM: 16710.4,
          gainM: 1210.6,
          gradient: 7.24,
          geometry: line,
        )
      )
    )
    check f["properties"]["kind"].getStr == "climb" and
      f["properties"]["id"].getInt == 70
    check f["properties"]["name"].getStr == "Farellones₁" and
      f["properties"]["category"].getStr == "HC"
    check f["properties"]["length_m"].getInt == 16710 and
      f["properties"]["gain_m"].getInt == 1211
    check f["properties"]["gradient"].getFloat == 7.2
    check f["properties"]["facts"].getStr == "category HC, 16.7km, +1,211m, 7.2%"
    check f["properties"].len == 8
      # (kind, id, name, category, length, gain, gradient, facts)
    let none = parseJson(
      climbFeature(
        Climb(id: 1, name: "x", lengthM: 1, gainM: 1, gradient: 1, geometry: line)
      )
    )
    check not none["properties"].hasKey("category")
    check none["properties"]["facts"].getStr == "0.0km, +1m, 1.0%" # (no category)

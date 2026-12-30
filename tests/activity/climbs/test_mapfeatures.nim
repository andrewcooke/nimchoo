## The climbs as GeoJSON features (climbs/mapfeatures.nim).

import std/[json, unittest]
import nimchoo/pkg/activity/climbs/mapfeatures

const line = """{"type":"LineString","coordinates":[[1,2],[3,4]]}"""

suite "climbs features":
  test "a climb has its name and facts, its category among them, and no look":
    let f = parseJson(
      climbFeature(
        Climb(
          id: 70,
          name: "Farellones₁",
          lengthM: 16710.4,
          gainM: 1210.6,
          gradient: 7.24,
          geometry: line,
        )
      )
    )
    check f["properties"]["kind"].getStr == "climb" and
      f["properties"]["id"].getInt == 70
    check f["properties"]["name"].getStr == "Farellones₁"
    check f["properties"]["length_m"].getInt == 16710 and
      f["properties"]["gain_m"].getInt == 1211
    check f["properties"]["gradient"].getFloat == 7.2
    check f["properties"]["facts"].getStr == "16.7km, +1,211m·HC, 7.2%"
    check f["properties"].len == 8
      # (kind, id, name, length, gain, gradient, facts, gates)
    let none = parseJson(
      climbFeature(
        Climb(id: 1, name: "x", lengthM: 1, gainM: 1, gradient: 1, geometry: line)
      )
    )
    check none["properties"]["facts"].getStr == "0.0km, +1m, 1.0%" # (no category)

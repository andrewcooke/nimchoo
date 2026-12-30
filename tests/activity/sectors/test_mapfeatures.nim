## The gates as GeoJSON features (sectors/mapfeatures.nim).

import std/[json, unittest]
import nimchoo/pkg/activity/sectors/mapfeatures

const cerro = Kinded(id: 7, name: "Cerro", one: "climb", many: "climbs")

suite "sectors features":
  test "a gate is a short line, with its sector, the kind, and which end":
    let j = parseJson(
      gateFeature(
        GateLine(sector: cerro, start: true, ends: [(-70.1, -33.2), (-70.2, -33.3)])
      )
    )
    check j["properties"]["kind"].getStr == "gate" and j["properties"]["id"].getInt == 7
    check j["properties"]["end"].getStr == "start" and
      j["properties"]["name"].getStr == "Cerro"
    check j["properties"]["sector"].getStr == "climb" and
      j["properties"]["sectors"].getStr == "climbs"
    check j["geometry"]["coordinates"].len == 2
    check parseJson(gateFeature(GateLine(sector: cerro, start: false)))["properties"][
      "end"
    ].getStr == "finish"

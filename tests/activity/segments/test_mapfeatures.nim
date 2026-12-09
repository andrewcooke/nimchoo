## The gates and the efforts as GeoJSON features (segments/mapfeatures.nim).

import std/[json, unittest]
import nimchoo/core/ids
import nimchoo/pkg/activity/segments/mapfeatures

const cerro = Kinded(id: 7, name: "Cerro", one: "climb", many: "climbs")

suite "segments features":
  test "a gate is a short line, with its segment, the kind, and which end":
    let j = parseJson(
      gateFeature(
        GateLine(segment: cerro, start: true, ends: [(-70.1, -33.2), (-70.2, -33.3)])
      )
    )
    check j["properties"]["kind"].getStr == "gate" and j["properties"]["id"].getInt == 7
    check j["properties"]["end"].getStr == "start" and
      j["properties"]["name"].getStr == "Cerro"
    check j["properties"]["segment"].getStr == "climb" and
      j["properties"]["segments"].getStr == "climbs"
    check j["geometry"]["coordinates"].len == 2
    check parseJson(gateFeature(GateLine(segment: cerro, start: false)))["properties"][
      "end"
    ].getStr == "finish"
  test "an effort is the positions between its times, with the times as text and the start as a whole number (valid JSON)":
    let j = parseJson(
      effortFeature(
        EffortLine(
          activityId: ActivityId(4),
          segment: cerro,
          startT: 1535371200.4,
          finishT: 1535371260.6,
          elapsedS: 3650.2,
          startM: 1253.4,
          points: @[(-70.1, -33.2), (-70.2, -33.3), (-70.3, -33.4)],
        )
      )
    )
    let p = j["properties"]
    check p["kind"].getStr == "effort" and p["activity"].getInt == 4 and
      p["id"].getInt == 7
    check p["start"].getStr == "2018-08-27T12:00:00Z" and
      p["finish"].getStr == "2018-08-27T12:01:01Z"
    check p["elapsed"].getStr == "1h00m50s" and p["started"].getStr == "1.3km"
    check j["geometry"]["coordinates"].len == 3

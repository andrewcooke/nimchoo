## The routes as GeoJSON features (activities/routefeatures.nim).

import std/[json, options, strutils, unittest]
import nimchoo/core/ids
import nimchoo/pkg/library/time/time
import nimchoo/pkg/activity/activities/routefeatures

const line = """{"type":"LineString","coordinates":[[1,2],[3,4]]}"""

suite "activities features: the routes":
  test "a feature has the properties and the geometry":
    let f = parseJson(
      routeFeature(
        Route(
          id: ActivityId(7),
          startT: UnixTime(1535371200),
          sport: "cycling",
          name: "Farellones and back",
          distanceM: some 11978.11,
          geometry: line,
        )
      )
    )
    check f["type"].getStr == "Feature"
    check f["properties"]["kind"].getStr == "route"
    check f["properties"]["id"].getInt == 7
    check f["properties"]["start"].getStr == "2018-08-27T12:00:00Z"
    check f["properties"]["sport"].getStr == "cycling"
    check f["properties"]["name"].getStr == "Farellones and back"
    check f["properties"]["distance_m"].getFloat == 11978.1
    check f["geometry"]["coordinates"].len == 2
  test "what is not known is left out":
    let f = parseJson(
      routeFeature(Route(id: ActivityId(1), startT: UnixTime(0), geometry: line))
    )
    check not f["properties"].hasKey("sport") and not f["properties"].hasKey("name")
    check not f["properties"].hasKey("distance_m")
    check f["properties"]["start"].getStr == "1970-01-01T00:00:00Z"
  test "text is escaped":
    let f = parseJson(
      routeFeature(
        Route(
          id: ActivityId(1), startT: UnixTime(0), sport: "a\"b\\c\n", geometry: line
        )
      )
    )
    check f["properties"]["sport"].getStr == "a\"b\\c\n"

suite "activities features: the file":
  const point =
    """{"type":"Feature","properties":{"kind":"x"},"geometry":{"type":"Point","coordinates":[1,2]}}"""
  test "valid JSON, a feature to a line, in the order given":
    let text = featureCollection(@[point, point.replace("\"x\"", "\"y\"")])
    let j = parseJson(text)
    check j["type"].getStr == "FeatureCollection"
    check j["features"].len == 2 and j["features"][1]["properties"]["kind"].getStr == "y"
    check text.countLines == 5 # { , 2 features, ]} (and the end)
  test "no features: still valid":
    check parseJson(featureCollection(@[]))["features"].len == 0

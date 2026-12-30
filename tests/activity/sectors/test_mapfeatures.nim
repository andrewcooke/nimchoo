## The gates as a property of a feature (sectors/mapfeatures.nim).

import std/[json, unittest]
import nimchoo/pkg/activity/sectors/mapfeatures

suite "sectors features":
  test "the gates are two lines, the start then the finish, each two points; none, an empty list":
    let j = parseJson(
      "{\"id\":7" &
        gatesProperty(
          [[(-70.1, -33.2), (-70.2, -33.3)], [(-70.5, -33.6), (-70.7, -33.8)]]
        ) & "}"
    )
    check $j["gates"] == "[[[-70.1,-33.2],[-70.2,-33.3]],[[-70.5,-33.6],[-70.7,-33.8]]]"
    check gatesProperty([]) == ",\"gates\":[]"

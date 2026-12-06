import std/[options, unittest]
import nimchoo/pkg/spine/user/zones

suite "user: the zones":
  test "five percentages, above 0 and increasing, written as they are read":
    check parseZones("68,83,94,105,121") == some(defaultZones)
    check parseZones("60,70.5,80,90,110") == some([60.0, 70.5, 80, 90, 110])
    check showZones(defaultZones) == "68,83,94,105,121"
    check parseZones(showZones([60.0, 70.5, 80, 90, 110])) ==
      some([60.0, 70.5, 80, 90, 110])
  test "anything else is refused":
    for bad in [
      "", "68,83,94,105", "68,83,94,105,121,130", "0,83,94,105,121", "-5,83,94,105,121",
      "68,83,83,105,121", "68,94,83,105,121", "68,83,x,105,121", "68;83;94;105;121",
      "nan,83,94,105,121", "68,83,94,105,inf",
    ]:
      check parseZones(bad).isNone

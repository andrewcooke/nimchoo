import std/[options, unittest]
import nimchoo/pkg/spine/user/zones

suite "user: the zones":
  test "two to eight percentages (three to nine zones), above 0 and increasing, written as they are read":
    check parseZones("68,83,94,105,121") == some(defaultZones)
    check parseZones("68%,83%,94,105%,121%") == some(defaultZones)
    check defaultZones.count == 6
    check parseZones("60,70.5,80,90,110").get.edges == @[60.0, 70.5, 80, 90, 110]
    check showZones(defaultZones) == "68,83,94,105,121"
    for text in ["60,70.5", "60,70.5,80", "10,20,30,40,50,60,70,80"]:
      check showZones(parseZones(text).get) == text
    check parseZones("60,70").get.count == 3
    check parseZones("10,20,30,40,50,60,70,80").get.count == 9
  test "anything else is refused":
    for bad in [
      "", "68", "10,20,30,40,50,60,70,80,90", "68,83,", "0,83,94,105,121",
      "-5,83,94,105,121", "68,83,83,105,121", "68,94,83,105,121", "68,83,x,105,121",
      "68;83;94;105;121", "nan,83,94,105,121", "68,83,94,105,inf",
    ]:
      check parseZones(bad).isNone

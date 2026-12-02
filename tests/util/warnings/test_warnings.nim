import std/unittest
import nimchoo/packages/util/warnings/warnings

suite "warnings: collected, never printed":
  test "each is added in order, with its kind and where":
    var ws: seq[Warning]
    ws.add(wkPositionJump, 12, "a jump")
    ws.add(wkPoorFirstFix, 3, "poor")
    check ws ==
      @[
        Warning(offset: 12, kind: wkPositionJump, msg: "a jump"),
        Warning(offset: 3, kind: wkPoorFirstFix, msg: "poor"),
      ]

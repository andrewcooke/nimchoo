import std/[options, unittest]
import nimchoo/core/line
import nimchoo/pkg/activity/altitude/rules

suite "the categories of climb":
  test "written with their unit, the biggest first":
    check categoryNames() == ["HC", "1C", "2C", "3C", "4C"]
    check lineOf(catHC).markupOf == "H<unit C>" and lineOf(cat3).markupOf == "3<unit C>"
  test "read as they are written, case ignored; never without the unit":
    for c in Category:
      check categoryNamed($c) == some(c)
    for text in ["HC", "hc"]:
      check categoryNamed(text) == some(catHC)
    for text in ["3", "H", "C", "", "5C", "HCC", "3 C", "3cat"]:
      check categoryNamed(text).isNone
  test "by the gain, each from its height":
    check categoryFor(79.9).isNone
    for (gain, c) in {
      80.0: cat4,
      159.0: cat4,
      160.0: cat3,
      320.0: cat2,
      640.0: cat1,
      800.0: catHC,
      2000.0: catHC,
    }:
      check categoryFor(gain) == some(c)

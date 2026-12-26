import std/[options, unittest]
import nimchoo/core/line
import nimchoo/pkg/activity/altitude/rules

suite "the categories of climb":
  test "written with their unit, the biggest first":
    check categoryNames() == ["Hcat", "1cat", "2cat", "3cat", "4cat"]
    check lineOf(catHC).markupOf == "H<unit cat>" and
      lineOf(cat3).markupOf == "3<unit cat>"
  test "read as they are written, case ignored, and HC; never without the unit":
    for c in Category:
      check categoryNamed($c) == some(c)
    for text in ["hcat", "HC", "hc", "HCAT"]:
      check categoryNamed(text) == some(catHC)
    for text in ["3", "H", "cat", "", "5cat", "HCcat", "3 cat"]:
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

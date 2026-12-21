import std/[strutils, unicode, unittest]
import nimchoo/core/[columns, line]
import nimchoo/pkg/library/ui/[style, units, vocabulary]
import nimchoo/pkg/activity/climbs/[report, work]
import ../../support/[amounts, rooms]

suite "climbs report: the words":
  test "kilometres to a tenth, the unit attached":
    check km(14520) == "14.5km"
    check km(1949) == "1.9km"
    check km(50) == "0.1km"

suite "climbs report: the display while they are worked out":
  test "one line, as every step's: the activities looked at, then the climbs and efforts made":
    let w = Worked(activities: 120, sectors: 12, efforts: 40)
    check progressLine(climbingProgress(120, 1986, w), false).text ==
      "finding climbs in 120/1,986 activities · climbs 12 · efforts 40"
    check progressLine(climbingProgress(1650, 1650, w), true).text ==
      "found climbs in 1,650/1,650 activities · climbs 12 · efforts 40"

suite "climbs report: the lines":
  test "the name leads a line, lined up by columns, and a long one is cut":
    check cut("short") == "short"
    check cut("x".repeat(40)) == "x".repeat(27) & "..."
    check cut("é".repeat(31)).runeLen == 30
    check cut("near San Carlos de Apoquindo Alto₁₃") ==
      "near San Carlos de Apoqui...₁₃"
    check cut("near San Carlos de Apoquindo Alto₁₃").runeLen == 30
    check cut("near San Carlos de Apoquindo₁₃") ==
      "near San Carlos de Apoquindo₁₃" # (fits)
    check columns(cut("北".repeat(20) & "₂")) <= 30 # (two columns a character)
    check cut("北".repeat(20) & "₂").endsWith("...₂")

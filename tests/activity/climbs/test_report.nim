import std/[strutils, unicode, unittest]
import nimchoo/core/[columns, line, markup]
import nimchoo/pkg/library/ui/[style, units]
import nimchoo/pkg/activity/climbs/[report, work]
import ../../support/[rooms, styles]

suite "climbs report: the words":
  test "kilometres to a tenth, the unit attached":
    check km(14520) == "14.5km"
    check km(1949) == "1.9km"
    check km(50) == "0.1km"

suite "climbs report: the display while they are worked out":
  test "two lines like the import's: plain, then the counts good joined by hidden dots":
    let lines =
      climbingLines(120, 1986, Worked(activities: 120, sectors: 12, efforts: 40))
    check lines.len == 2
    check lines[0].text == "climbing 120 / 1,986 activities"
    check styleOf(lines[0][0]) == "em" and styleOf(lines[0][1]) == ""
    check lines[0][0].text == "climbing 120" # (the number is in the title's style too)
    check lines[1].text == "climbs 12 · efforts 40"
    check styleOf(lines[1][0]) == "good" and styleOf(lines[1][2]) == "good"
    check lines[1][1].text == " · " and styleOf(lines[1][1]) == "hide"
  test "the line after the display, as the import has one: what was made in `good`":
    check workedLine(Worked(activities: 1650, sectors: 138, efforts: 2661)) ==
      ~"found <good 138 new climbs> and <good 2,661 efforts> in 1,650 activities"
    check workedLine(Worked(activities: 1, sectors: 1, efforts: 1)).text ==
      "found 1 new climb and 1 effort in 1 activity"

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

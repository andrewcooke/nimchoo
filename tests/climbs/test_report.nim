import ../support/rooms
import std/[options, strutils, unicode, unittest]
import nimchoo/packages/segments/places
import nimchoo/packages/climbs/report
import nimchoo/packages/climbs/work
import nimchoo/packages/db/store
import nimchoo/packages/ui/units
import nimchoo/packages/ui/style
import ../support/[climbdata, userdata]
import ../support/styles

suite "climbs report: the words":
  test "a time, to the second":
    check duration(552.4) == "9:12"
    check duration(59.6) == "1:00"
    check duration(0) == "0:00"
    check duration(3723) == "1:02:03"
    check duration(7751.0) == "2:09:11"
  test "kilometres to a tenth, the unit attached":
    check km(14520) == "14.5km"
    check km(1949) == "1.9km"
    check km(50) == "0.1km"

suite "climbs report: the display while they are worked out":
  test "two lines like the import's: plain, then the counts good joined by hidden dots":
    let lines =
      climbingLines(120, 1986, Worked(activities: 120, segments: 12, efforts: 40))
    check lines.len == 2
    check lines[0].text == "climbing 120 / 1,986 activities"
    check styleOf(lines[0][0]) == "em" and styleOf(lines[0][1]) == ""
    check lines[0][0].text == "climbing 120" # (the number is in the title's style too)
    check lines[1].text == "climbs 12 · efforts 40"
    check styleOf(lines[1][0]) == "good" and styleOf(lines[1][2]) == "good"
    check lines[1][1].text == " · " and styleOf(lines[1][1]) == "hide"
  test "the line after the display, as the import has one":
    check workedText(Worked(activities: 1650, segments: 138, efforts: 2661)) ==
      "1,650 activities: 138 new climbs, 2,661 efforts"
    check workedText(Worked(activities: 1, segments: 1, efforts: 1)) ==
      "1 activity: 1 new climb, 1 effort"

suite "climbs report: the lines":
  test "the segments, with headings: only the climbs, how often ridden, and the mark of a name given by hand":
    let lines = segmentLines(
      @[
        SegmentRow(
          id: 20,
          lengthM: 14900,
          gainM: 1109,
          gradient: 7.4,
          category: some("HC"),
          efforts: 1,
          name: "unnamed",
          manual: true,
        ),
        SegmentRow(
          id: 3,
          lengthM: 4900,
          gainM: 245,
          gradient: 5.0,
          category: some("3"),
          efforts: 0,
          name: "unnamed",
        ),
      ],
      120,
    ).texts
    check lines[0].startsWith("climb") and "length" in lines[0] and "efforts" in lines[
      0
    ] and "best" notin lines[0]
    check cellsOf(lines[2])[1 .. 4] == @["HC", "14.9", "+1109", "7.4"] and
      cellsOf(lines[3])[1 .. 4] == @["3", "4.9", "+245", "5.0"]
    check lines[2].endsWith("manual") and lines[3].endsWith("0")
    let named = segmentLines(
      @[
        SegmentRow(
          id: 20,
          lengthM: 14900,
          gainM: 1109,
          gradient: 7.4,
          category: some("HC"),
          name: "near Farellones₁",
          efforts: 1,
        )
      ],
      120,
    ).texts
    check named[2].startsWith("near Farellones₁")
  test "the name leads a line, lined up by characters, and a long one is cut":
    check cut("short") == "short"
    check cut("x".repeat(40)) == "x".repeat(27) & "..."
    check cut("é".repeat(31)).runeLen == 30
    check cut("near San Carlos de Apoquindo Alto₁₃") ==
      "near San Carlos de Apoqui...₁₃"
    check cut("near San Carlos de Apoquindo Alto₁₃").runeLen == 30
    check cut("near San Carlos de Apoquindo₁₃") ==
      "near San Carlos de Apoquindo₁₃" # (fits)

suite "climbs report: from the tables":
  test "the segments: how often each was ridden, by anyone":
    let s = fresh("segments")
    defer:
      s.close()
    addUser(s.path, "bob")
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "bob", "two", 2_000_000, 6.0, eastbound(6.0))
    discard ensureClimbs(s)
    let rows = allSegments(s)
    check rows.len == 1 and rows[0].efforts == 2

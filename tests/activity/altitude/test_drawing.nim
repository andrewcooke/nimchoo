import std/[algorithm, math, options, sequtils, strutils, unicode, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/activity/altitude/drawing

func climb(): seq[float] =
  ## a dot a step: at `rideScale.along` (250m), 2.5km flat at 600m, 5km up at 8% to 1,000m, 2.5km flat.
  for i in 0 .. 10:
    result.add 600.0
  for i in 1 .. 20:
    result.add 600.0 + 20.0 * float(i)
  for i in 1 .. 10:
    result.add 1000.0

func times(n: int): seq[float] =
  ## A second for each step.
  toSeq(0 ..< n).mapIt(float(it))

func bare(p: Picture): seq[Line] =
  ## The profile with no extent chosen.
  p(none(Extent)).lines

let elev = climb()
let picture = sketch(elev, times(elev.len), rideScale.along)
let plain = picture.bare

suite "altitude: the profile of a ride, drawn":
  test "to scale: a row for every four dots of 20m, the heights at the top and bottom, the distances under it":
    check plain.len == 8
      # (600m to 1,000m: dots 30 to 50, in 6 rows of 4 from dot 28, 560m; then the axis and the distances)
    check plain[0].text.startsWith("1,020m ")
    check plain[5].text.startsWith("  560m ")
    check plain[7].text.strip == "0         5         10km" # (5km in ten characters)
    check elev.heights == some(600.0 .. 1000.0)
    let km = plain[7].filterIt(it.text == "km")
    check km.len == 1 and km[0].styles == @[styleName"unit"]
    let metres = plain[0].filterIt(it.text == "m")
    check metres.len == 1 and metres[0].styles == @[styleName"unit"]

  test "a line of braille joined from dot to dot, however steep":
    for l in plain[0 .. 5]:
      check l.text.runeLen > 7 # (every row of the profile has some of the line)
    check plain[4].text.contains("⡠⠊")

  test "each character in the colour of its gradient, -12% at 0 of the scale, +12% at 1":
    func shades(l: Line): seq[string] =
      for s in l:
        if s.styles.len == 2 and s.styles[0] == anyStyle(gradientScale):
          result.add $s.styles[1]

    check "0.50" in shades(plain[5]) # (flat)
    check "0.83" in shades(plain[3]) # (8% up)
    let down = sketch(elev.reversed, times(elev.len), rideScale.along).bare
    check "0.17" in shades(down[3]) # (8% down)
    let steep = sketch(@[0.0, 100.0, 200.0], times(3), rideScale.along).bare
    check "1.00" in shades(steep[^3]) # (50%: as steep as the scale goes)

  test "the axis, thin in `hide`, is thicker over the extent chosen, nothing else moving; its columns are where it is":
    check plain[6].text == " ".repeat(7) & "─".repeat(21)
    check plain[6].filterIt("─" in it.text).allIt(it.styles == @[styleName"hide"])
    let climbing = Extent(start: 10, finish: 30)
      # (from the 10th dot, the 5th character, to the 30th)
    let drawn = picture(some(climbing))
    let chosen = drawn.lines
    check chosen[6].text ==
      " ".repeat(7) & "─".repeat(5) & "━".repeat(10) & "─".repeat(6)
    check chosen[6].filterIt("━" in it.text).allIt(it.styles.len == 0)
    check drawn.chosen == some(12 .. 21)
    for k in [0, 1, 2, 3, 4, 5, 7]:
      check chosen[k] == plain[k]

  test "the shortest extent is a character; one past the end stops at it":
    func thick(e: Extent): int =
      let p = sketch(climb(), times(41), rideScale.along)
      p(some(e)).lines[6].text.toRunes.countIt($it == "━")

    check thick(Extent(start: 10, finish: 10)) == 1
    check thick(Extent(start: 40, finish: 99)) == 1
    check thick(Extent(start: 30, finish: 99)) == 5

  test "an extent wider than the window: smaller by the square root of 2 both ways, until it fits; as many lines":
    let ride = climb().mapIt(@[it, it, it, it]).concat # (164 dots: 41km)
    proc p(e: Extent, columns: int): Pictured =
      sketch(ride, times(ride.len), rideScale.along, columns)(some(e))

    func peak(ls: seq[Line]): int =
      ## The rows of the profile that are drawn on.
      ls[0 ..^ 3].countIt(it.text.strip.len > 0)

    let whole = sketch(ride, times(ride.len), rideScale.along).bare
    for (columns, dots, km) in [(90, 164, "40km"), (80, 116, "40km"), (50, 82, "40km")]:
      let d = p(Extent(start: 0, finish: 163), columns)
      check d.lines.len == whole.len
      check d.chosen.get.len <= columns - 2
      check d.lines[^2].text.strip.runeLen == dots div 2
      check d.lines[^1].text.strip.endsWith(km)
      check abs(d.lines.peak - whole.peak * dots div 164) <= 1
      # (every tick a character of its own, with a space after it)
      check d.lines[^1].text.strip.split(" ").countIt(it.len > 0) ==
        (if columns == 50: 5 else: 9)
    check p(Extent(start: 0, finish: 20), 50).lines[0 ..^ 3] == whole[0 ..^ 3]
      # (what fits is to the usual scale)
    check p(Extent(start: 0, finish: 163), 1).chosen.get.len == 1
      # (however narrow the window, it ends)

  test "a profile of a row or two, however small it is drawn, takes no more lines":
    for up in 0 .. 60:
      let low = toSeq(0 .. 400).mapIt(610.0 + float(up * (it mod 2)))
      let p = sketch(low, times(low.len), rideScale.along)
      for columns in [10, 20, 40, 80, 160]:
        let fit = sketch(low, times(low.len), rideScale.along, columns)
        check fit(some(Extent(start: 0, finish: 400))).lines.len == p.bare.len

  test "too high for its rows, it is drawn with the fewest metres a dot that fit; the colours do not change":
    for rows in 3 .. 12:
      let p = sketch(elev, times(elev.len), rideScale.along, rows = rows).bare
      check p.len <= max(3, rows)
      if rows >= 8:
        check p == plain # (no lower than it needs, no higher than to scale)
    let low = sketch(elev, times(elev.len), rideScale.along, rows = 5).bare
    check low.len in 4 .. 5 and low[^1].text.strip == plain[^1].text.strip
    func shades(ls: seq[Line]): seq[string] =
      for l in ls:
        for s in l:
          if s.styles.len == 2:
            result.add $s.styles[1]
      result = result.deduplicate.sorted

    check shades(low) == shades(plain)

  test "one to fill the width does, its heights in proportion: a slope takes as many rows however long it is":
    for columns in [40, 80, 100, 173]:
      var rows: seq[int]
      for metres in [400.0, 1000, 1875, 14_500, 48_000]:
        let frame = Frame(heights: 990.0 .. 990.0 + 0.07 * metres, length: metres)
        let scale = frame.filling(columns, unbounded)
        check frame.columns(scale) + frame.gutter(scale) in columns - 1 .. columns
          # (one spare where the scale that leaves room for the labels needs less)
        let up = toSeq(0 .. 100).mapIt(990.0 + 0.07 * metres * float(it) / 100)
        let drawn = drawnIn(up, metres / 100, frame, scale, 0)
        check drawn.lines[^2].text.runeLen == frame.columns(scale) + frame.gutter(scale)
        check drawn.lines[0].text.runeLen == drawn.lines[^2].text.runeLen
          # (the line goes to the end)
        check scale.tick >= 10 * 2 * scale.along * 0.999
        rows.add rowsOf(frame.heights, scale.up)
      check rows.max - rows.min <= 1
      if columns == 100:
        check rows.max in 16 .. 18

  test "one to fill the width that would be too high is lower, as wide; a narrow window does not end it":
    let frame = Frame(heights: 0.0 .. 700.0, length: 5000)
    for rows in 1 .. 12:
      let scale = frame.filling(80, rows)
      check rowsOf(frame.heights, scale.up) in max(1, rows - 1) .. rows
      check frame.columns(scale) + frame.gutter(scale) in 79 .. 80
    for columns in -3 .. 20:
      check frame.columns(frame.filling(columns, 5)) >= 10

  test "values spread over the dots: closer than their steps on straight lines between them, a gap as it was":
    check spread(@[0.0, 10, 20], 5, 2.5) == @[0.0, 5, 10, 15, 20]
    check spread(@[0.0, 10, 20, 30, 40], 5, 10) == @[0.0, 20, 40]
    let holed = spread(@[0.0, NaN, 20], 5, 2.5)
    check holed.mapIt(it.isNaN) == @[false, true, true, true, false]
    check spread(@[7.0], 5, 2.5) == @[7.0]

  test "the sparkline is the profile in one row, scaled to it":
    check sparkline(elev).text.runeLen == sparkColumns
    check sparkline(elev).text.startsWith("⣀") and sparkline(elev).text.endsWith(
      "⠉"
    )
    check sparkline(@[5.0, 5.0], 2).text == "⣀⣀" # (flat: along the bottom)

  test "the part of the sparkline out of sight is in `hide`":
    let p = picture(none(Extent)) # (7 columns of heights, 21 of profile)
    proc hidden(seen: Slice[int]): seq[int] =
      ## The characters hidden at the left, those shown, those hidden at the right.
      let line = p.headline(seen)
      check line.text == sparkline(elev).text
      check line.mapIt(it.styles.len) == @[1, 0, 1]
      check line[0].styles == @[styleName"hide"] and line[2].styles == line[0].styles
      line.mapIt(it.text.runeLen)

    check hidden(0 .. 79) == @[0, 40, 0]
    check hidden(7 .. 27) == @[0, 40, 0]
    check hidden(0 .. 13) == @[0, 13, 27] # (the first 7 of 21)
    check hidden(14 .. 20) == @[13, 14, 13]
    check hidden(27 .. 60) == @[38, 2, 0]
    check hidden(0 .. 2) == @[0, 1, 39] # (some of it always shown)

  test "nothing without an altitude; a gap where there is none":
    check heights(@[NaN, NaN]).isNone
    var holed = elev
    for i in 14 .. 16:
      holed[i] = NaN
    check sketch(holed, times(holed.len), rideScale.along).bare.len == plain.len

import std/[algorithm, math, sequtils, strutils, unicode, unittest]
import nimchoo/core/line
import nimchoo/pkg/activity/altitude/[drawing, marks]

func climb(): seq[float] =
  ## a dot a step: at `dotM` (250m), 2.5km flat at 600m, 5km up at 8% to 1,000m, 2.5km flat.
  for i in 0 .. 10:
    result.add 600.0
  for i in 1 .. 20:
    result.add 600.0 + 20.0 * float(i)
  for i in 1 .. 10:
    result.add 1000.0

func times(n: int): seq[float] =
  ## A second for each step.
  toSeq(0 ..< n).mapIt(float(it))

func mark(side: MarkSide, start, finish: float, n: int): Mark =
  Mark(side: side, startEpoch: start, finishEpoch: finish, number: n)

let elev = climb()
let plain = sketch(elev, times(elev.len), dotM, @[])

suite "altitude: the profile of a ride, drawn":
  test "to scale: a row for every four dots of 20m, the heights at the top and bottom, the distances under it":
    check plain.lines.len == 7
      # (600m to 1,000m: dots 30 to 50, in 6 rows of 4 from dot 28, 560m; then the distances)
    check plain.lines[0].text.startsWith("1,020m ")
    check plain.lines[5].text.startsWith("  560m ")
    check plain.lines[6].text.strip == "0         5         10km"
      # (5km in ten characters)
    check plain.lowest == 600.0 and plain.highest == 1000.0
    let km = plain.lines[6].filterIt(it.text == "km")
    check km.len == 1 and km[0].styles == @[styleName"unit"]
    let metres = plain.lines[0].filterIt(it.text == "m")
    check metres.len == 1 and metres[0].styles == @[styleName"unit"]

  test "a line of braille joined from dot to dot, however steep":
    for l in plain.lines[0 .. 5]:
      check l.text.runeLen > 7 # (every row of the profile has some of the line)
    check plain.lines[4].text.contains("⡠⠊")

  test "each character in the colour of its gradient, -12% at 0 of the scale, +12% at 1":
    func shades(l: Line): seq[string] =
      for s in l:
        if s.styles.len == 2 and s.styles[0] == anyStyle(gradientScale):
          result.add $s.styles[1]

    check "0.50" in shades(plain.lines[5]) # (flat)
    check "0.83" in shades(plain.lines[3]) # (8% up)
    let down = sketch(elev.reversed, times(elev.len), dotM, @[])
    check "0.17" in shades(down.lines[3]) # (8% down)
    let steep = sketch(@[0.0, 100.0, 200.0], times(3), dotM, @[])
    check "1.00" in shades(steep.lines[^2]) # (50%: as steep as the scale goes)

  test "a mark above is a line over its stretch with its number at the end, as low as it goes over the profile":
    let s = sketch(elev, times(elev.len), dotM, @[mark(msAbove, 10, 30, 1)])
    check s.lines[0].text == "1,100m      ⠒⠒⠒⠒⠒⠒⠒⠒⠒⠒¹"
      # (from the 10th dot, the 5th character, to the 30th, a row above the climb's top)
    check s.lines.len == plain.lines.len + 1 # (a row of its own, over the climb's top)
    check s.lines[0].filterIt(it.text in ["⠒", "¹"]).allIt(
      it.styles == @[styleName"hide"]
    ) # (behind the profile)

  test "a mark within another goes under it: the shortest first":
    let s = sketch(
      elev, times(elev.len), dotM, @[mark(msAbove, 10, 30, 1), mark(msAbove, 20, 30, 2)]
    )
    check s.lines[0].text.endsWith("⠒⠒⠒⠒⠒⠒⠒⠒⠒⠒¹")
    check s.lines[1].text.endsWith("⠒⠒⠒⠒⠒²")

  test "marks below share a row where they do not overlap, with a character between":
    let s = sketch(
      elev,
      times(elev.len),
      dotM,
      @[mark(msBelow, 0, 10, 1), mark(msBelow, 5, 15, 2), mark(msBelow, 20, 25, 3)],
    )
    check s.lines[^2].text.strip == "⠒⠒⠒⠒⠒₁    ⠒⠒₃"
    check s.lines[^1].text.strip == "⠒⠒⠒⠒⠒₂"

  test "the sparkline is the profile in one row, scaled to it":
    check plain.sparkline.text.runeLen == sparkColumns
    check plain.sparkline.text.startsWith("⣀") and plain.sparkline.text.endsWith(
      "⠉"
    )
    check sparkline(@[5.0, 5.0], 2).text == "⣀⣀" # (flat: along the bottom)

  test "nothing without an altitude; a gap where there is none":
    check sketch(@[NaN, NaN], times(2), dotM, @[]).lines.len == 0
    var holed = elev
    for i in 14 .. 16:
      holed[i] = NaN
    check sketch(holed, times(holed.len), dotM, @[]).lines.len == plain.lines.len

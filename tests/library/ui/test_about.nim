import std/[tables, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/ui/about

func e(start, finish: float): Extent =
  Extent(start: start, finish: finish)

suite "about: the band a cell is of":
  let bands: Bands = @[(e(0, 10), 1), (e(10, 14), 2), (e(20, 30), 1), (e(30, 31), 3)]
  test "the one with the most of its time, all its visits together":
    check bands.mostIn(@[("a", e(0, 12))]) == {"a": 1}.toTable
    check bands.mostIn(@[("a", e(8, 14))]) == {"a": 2}.toTable
    # (2s of band 1, 4s of band 2; and later 3s more of band 1)
    check bands.mostIn(@[("a", e(8, 14)), ("b", e(14, 20)), ("a", e(20, 23))]) ==
      {"a": 1}.toTable
  test "a cell in no band is left out; as much of two is the lower":
    check bands.mostIn(@[("a", e(14, 20)), ("b", e(40, 50))]).len == 0
    check bands.mostIn(@[("a", e(6, 14))]) == {"a": 1}.toTable
    check mostIn[string](@[], @[("a", e(0, 1))]).len == 0
  test "each band's part of the cells adds up to all of them":
    var pieces: seq[tuple[cell: int, extent: Extent]]
    for k in 0 ..< 31:
      pieces.add (k div 3, e(float(k), float(k + 1)))
    let most = bands.mostIn(pieces)
    check most.len == 10 # (of 11: 15 to 18 is in none)
    check most[0] == 1 and most[4] == 2 and most[10] == 3

suite "about: comparing":
  test "a stretch and a band, by what they say":
    let zone = About(kind: abBand, bands: @[(e(0, 1), 1)], band: 1)
    var other = zone
    other.band = 2
    check stretch(1, 0, 1) == stretch(1, e(0, 1)) and
      stretch(1, 0, 1) != stretch(1, 0, 2) and stretch(1, 0, 1) != stretch(2, 0, 1)
    check zone == zone and zone != other and zone != stretch(1, 0, 1)
    other = zone
    other.styles = @[styleName"em"]
    check zone != other

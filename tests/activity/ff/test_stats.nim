import std/[options, sequtils, unittest]
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/activity/ff/stats

suite "ff stats: standing among the earlier days":
  test "the value, and how many of the days before were higher":
    let st = standing(20, [10.0, 20, 30, 40, 50, 40, 30])
    check st.value == 20 and st.earlier == 7 and st.higher == 5
      # 30, 40, 50, 40, 30 are higher than 20; an equal one is not
  test "the highest value so far: none were higher; the lowest: all":
    check standing(60, [10.0, 50]).higher == 0
    check standing(5, [10.0, 50]).higher == 2
  test "the first day has nothing to compare with":
    check standing(5, []) == Standing(value: 5, earlier: 0, higher: 0)

suite "ff stats: the line":
  test "wording of the share":
    check top(Standing(value: 1, earlier: 120, higher: 0)).markupOf == "top 0<unit %>"
    check top(Standing(value: 1, earlier: 3, higher: 3)).markupOf == "top 100<unit %>"
    check top(Standing(value: 1, earlier: 200, higher: 8)).markupOf == "top 4<unit %>"
    check top(Standing(value: 1, earlier: 1000, higher: 2)).markupOf ==
      "top \\<1<unit %>"
    check top(Standing(value: 1, earlier: 1000, higher: 999)).markupOf ==
      "top \\>99<unit %>"
    check top(Standing(value: 1, earlier: 0, higher: 0)).markupOf == "top 0<unit %>"
  test "one curve of one model, its number emphasised in the curve's style":
    let l = noteLine(
      "2026-11-03 15:00",
      "default",
      "fitness",
      styleName"good",
      some(Standing(value: 71.4894, earlier: 200, higher: 8)),
    )
    check l.text == "2026-11-03 15:00  default  fitness: 71.5 (top 4%)"
    var styled: seq[(string, seq[string])]
    for sp in l:
      if sp.styles.len > 0:
        styled.add (sp.text, sp.styles.mapIt($it))
    check styled ==
      @[
        ("71.5 (", @["good", "em"]),
        ("top 4", @["good", "em"]),
        ("%", @["good", "em", "unit"]),
        (")", @["good", "em"]),
      ]
  test "no earlier days: the value only; no value yet: a dash":
    let one = some(Standing(value: 1, earlier: 0, higher: 0))
    check noteLine("x", "m", "fitness", styleName"good", one).text ==
      "x  m  fitness: 1.0"
    check noteLine("x", "m", "fatigue", styleName"bad", none(Standing)).text ==
      "x  m  fatigue: -"

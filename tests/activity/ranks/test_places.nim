import std/[options, unittest]
import nimchoo/core/line
import nimchoo/pkg/activity/ranks/[places, ranks]

func standing(ranks: array[Period, int]): Standing[int64] =
  for p in Period:
    result.places[p] = some(Place(rank: ranks[p], total: 10))

suite "ranks: how a place is written":
  test "gold, silver and bronze for the first three among at least three; the theme's styles":
    check Place(rank: 1, total: 3).medal == some(mdGold)
    check Place(rank: 2, total: 40).medal == some(mdSilver)
    check Place(rank: 3, total: 3).medal == some(mdBronze)
    check Place(rank: 4, total: 40).medal.isNone
    check Place(rank: 1, total: medalAmong - 1).medal.isNone
      # (the first ride over a sector is 1 of 1)
    for m in Medal:
      check $m.style in programStyles
  test "a place written":
    check placeText(Place(rank: 3, total: 40)) == "3/40"
  test "the tally counts each figure's best medal":
    let two = tally([standing([3, 2, 5, 6]), standing([4, 3, 9, 9])])
    check two.figure.text == "2" and two.details.text == "1 silver, 1 bronze"
    check tally([standing([4, 5, 6, 7])]).details.text == "no medals"
    let kinds =
      tally([standing([4, 5, 6, 7]), standing([4, 5, 6, 7])], @["1 climb", "1 segment"])
    check kinds.figure.text == "2 (1 climb, 1 segment)"
      # (what they are, when there are several kinds)

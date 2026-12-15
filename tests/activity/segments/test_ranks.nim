## The bests and places of a segment's attempts by period (segments/ranks.nim, `periodsOf`), from made-up attempts.

import std/[options, unittest]
import nimchoo/pkg/spine/importer/describe
import nimchoo/pkg/activity/ranks/ranks
import nimchoo/pkg/activity/segments/ranks

const day = 86400.0
let now = 950.0 * day # (the last twelve months: from day 585)

func attempt(at, elapsed: float, selected = false, sport = "cycling"): Attempt =
  Attempt(
    at: at, elapsed: elapsed, selected: selected, activity: ActivityInfo(sport: sport)
  )

suite "segments: the attempts by period":
  test "the best selected, and in each period the best and its place; ..all and ..12m look back from it":
    let p = periodsOf(
      @[
        attempt(100 * day, 300),
          # (over a year before today, within a year before the selected)
        attempt(500 * day, 400, selected = true),
        attempt(600 * day, 350, selected = true),
        attempt(900 * day, 380),
      ],
      now,
    )
    check p.chosen.get.at == 600 * day
    check p.periods[pdAllTime].best.get.elapsed == 300 and
      p.periods[pdAllTime].place == some(Place(rank: 2, total: 4))
    check p.periods[pdTwelveMonths].best.get.elapsed == 350 and
      p.periods[pdTwelveMonths].place == some(Place(rank: 1, total: 2))
    check p.periods[pdThen].best.get.elapsed == 300 and
      p.periods[pdThen].place == some(Place(rank: 2, total: 3))
    check p.periods[pdThenTwelveMonths].best.get.elapsed == 350 and
      p.periods[pdThenTwelveMonths].place == some(Place(rank: 1, total: 2))

  test "only the attempts of the selected best's sport count; of equal times the earlier is the best":
    let p = periodsOf(
      @[
        attempt(700 * day, 200, sport = "running"),
        attempt(800 * day, 300),
        attempt(850 * day, 300, selected = true, sport = "Cycling"),
      ],
      now,
    )
    check p.periods[pdAllTime].best.get.at == 800 * day
    check p.periods[pdAllTime].place == some(Place(rank: 1, total: 2))

  test "with nothing selected, no places and nothing looked back from; the bests of today's periods stand":
    let p = periodsOf(@[attempt(100 * day, 300), attempt(900 * day, 320)], now)
    check p.chosen.isNone
    check p.periods[pdAllTime].best.get.elapsed == 300 and
      p.periods[pdTwelveMonths].best.get.elapsed == 320
    check p.periods[pdThen].best.isNone and p.periods[pdThenTwelveMonths].best.isNone
    for q in Period:
      check p.periods[q].place.isNone

import std/[options, unittest]
import nimchoo/pkg/library/ride/stretch
import nimchoo/pkg/library/time/time
import nimchoo/pkg/activity/activities/temperature

func at(s: int64): UnixTime =
  UnixTime(s)

let riding = Span(startT: at(0), endT: at(1000))

suite "activities: the temperature of a ride while active":
  test "the average over the time, each reading holding until the next; the lowest and highest":
    let t =
      temperatureOf([(at(0), 10.0), (at(10), 20.0), (at(40), 30.0)], riding, @[]).get
    check t.lowest == 10.0 and t.highest == 30.0
    check t.average == (10.0 * 10 + 20.0 * 30 + 30.0 * float(heldS)) / float(40 + heldS)
      # (the last holds for `heldS`)
  test "a reading holds no longer than heldS: a gap is not a temperature":
    let t = temperatureOf([(at(0), 10.0), (at(1000 - heldS), 20.0)], riding, @[]).get
    check t.average == 15.0 # (each held `heldS`, not the first for the gap)
  test "the breaks that leave time out are left out, and the time before and after the riding; others count":
    let pause = Break(startT: at(100), endT: at(200), kind: bkPause)
    let t = temperatureOf(
      [(at(-100), 99.0), (at(120), -40.0), (at(300), 5.0), (at(1000), 99.0)],
      riding,
      @[pause],
    ).get
    check t.lowest == 5.0 and t.highest == 5.0 and t.average == 5.0
      # (each held `heldS`: before the riding, in the pause, at its end)
    let edge = temperatureOf([(at(170), 1.0), (at(300), 5.0)], riding, @[pause]).get
    check edge.lowest == 1.0 # (held past the pause's end: its last 30 seconds count)
    check edge.average == (1.0 * 30 + 5.0 * float(heldS)) / float(30 + heldS)
    check temperatureOf([(at(120), 3.0)], riding, @[pause]).isNone
      # (none in the active time: none)
    let gpsError = Break(startT: at(100), endT: at(200), kind: bkError)
    check gpsError.kind notin timeBreaks
    check temperatureOf([(at(120), 3.0)], riding, @[gpsError]).get.average == 3.0

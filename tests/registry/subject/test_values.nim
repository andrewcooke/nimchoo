## The values of a subject's things (registry/subject/values.nim) and their quantities (library/ui/quantity.nim).

import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[extension, line, markup]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/db/sqltext
import nimchoo/pkg/registry/subject/[sort, subjects, values]
from nimchoo/registry import extensions
import ../../support/amounts

func value(name: string, q: Quantity, shown = false, subject = "things"): Value =
  Value(
    subject: subject,
    name: name,
    quantity: q,
    descending: true,
    help: ~"the {name}",
    first: ~"the most first",
    total: toSum,
    shown: shown,
    sql: sqlFrom("t." & name, ""),
  )

type
  State = object
    values: seq[Value]
    ranges: seq[ValueRange]
    help: bool

  Only = enum
    oOnly

proc finish(m: Only, p: State): Parsed[seq[ValueRange]] {.nimcall.} =
  parsedOk(p.ranges)

proc take(p: var State, name, text: string): Problem {.nimcall.} =
  let v = p.values.named(name)
  var spread: Option[Spread]
  result = takeSpread(v, text, spread)
  if spread.isSome:
    p.ranges.add ValueRange(value: v, spread: spread.get)

suite "values: each quantity written and read one way":
  test "a range as its figures are written: the unit once, after the last number; a time carries its own at each end":
    check writtenRange(quHeartRate, none(float), some(115.0)) == "..115bpm"
    check writtenRange(quHeartRate, some(164.0), none(float)) == "164bpm.."
    check writtenRange(quHeartRate, some(115.0), some(130.0)) == "115..130bpm"
    check writtenRange(quHeight, some(500.0), some(1000.0)) == "+500..+1,000m"
    check writtenRange(quDuration, some(3600.0), some(9000.0)) == "1h00m..2h30m"
    check writtenRange(quTemperature, some(-3.0), some(27.0)) == "-3..27°C"
  test "a figure is written with its unit, in a cell and as a total; a time carries its own":
    check written(quDistance, 102650.0) == "102.7km"
    check written(quHeight, 1234.4) == "+1,234m"
    check written(quDuration, 5400.0) == "1h30m"
    check written(quDuration, 6650.0) == "1h51m" # (to the minute from an hour)
    check written(quExactDuration, 6650.0) == "1h50m50s"
      # (a climb's time: to the second)
    check written(quGradient, 5.0) == "5.0%"
    check written(quCount, 1200.0) == "1,200"
    check written(quSpeed, 70.0) == "70.0kmh"
    check written(quHeartRate, 192.0) == "192bpm"
    check written(quTemperature, 18.4) == "18°C" # (whole degrees)
    check written(quTemperature, -0.4) == "0°C"
  test "an end of a range has the quantity's unit, or none":
    check endParser(quDistance)("5km") == some(5000.0)
    check endParser(quHeight)("500m") == some(500.0)
    check endParser(quDuration)("1h30m") == some(5400.0)
    check endParser(quExactDuration)("1h50m50s") == some(6650.0)
    check endParser(quGradient)("5.5") == some(5.5)
    check endParser(quCount)("3") == some(3.0)
    check endParser(quSpeed)("25") == some(25.0) and
      endParser(quHeartRate)("140") == some(140.0)
    check endParser(quCount)("3km").isNone and endParser(quDistance)("3").isNone
  test "a bare number is given a unit after asking, where the quantity has one":
    check fill(quDistance).get.unit == "km" and fill(quHeight).get.unit == "m"
    check fill(quDuration).get.unit == "h"
    check fill(quExactDuration).get.unit == "m"
      # (a climb's time: minutes, not hours nor seconds)
    check fill(quGradient).isNone and fill(quCount).isNone
    check fill(quSpeed).isNone and fill(quHeartRate).isNone # (a number in kmh, bpm)

suite "values: the totals on the last line of a list":
  test "a column always shown has no name; any other has its name, with spaces":
    check totalText(value("distance", quDistance, shown = true), 58_144_300.0, 3, 3).markupOf ==
      "58,144.3<unit km>"
    check totalText(value("ascent", quHeight), 718642.0, 3, 3).markupOf ==
      "ascent +718,642<unit m>"
    check totalText(value("max-speed", quSpeed), 62.1, 3, 3).markupOf ==
      "max speed 62.1<unit kmh>"
  test "a total of only some of the rows says of how many":
    check totalText(value("ascent", quHeight), 718642.0, 1118, 1122).markupOf ==
      "ascent +718,642<unit m> (of 1,118)"
  test "the totals follow the count after a semicolon; none, nothing":
    check totalsTail(@[~"1.0km", ~"ascent 2m"]).plainText == "; 1.0km, ascent 2m"
    check totalsTail(@[]).len == 0

suite "values: what a subject's command makes of them":
  let values = @[
    value("distance", quDistance, shown = true),
    value("gain", quHeight),
    value("efforts", quCount),
    value("other", quCount, subject = "others"),
  ]
  test "a subject's values are its own, in the registry's order":
    check valuesOf(values, "things").mapIt(it.name) == @["distance", "gain", "efforts"]
  test "the columns: those shown unless told otherwise, and those used, in order":
    let mine = valuesOf(values, "things")
    check columnsOf(mine, newSeq[string]()).mapIt(it.name) == @["distance"]
    check columnsOf(mine, @["efforts", "start"]).mapIt(it.name) ==
      @["distance", "efforts"]
  test "the tables the values used read: each once, and none of the others":
    var a = value("a", quCount)
    a.tables = @["effort"]
    var b = value("b", quCount)
    b.tables = @["effort", "terrain"]
    let all = @[a, b, value("c", quCount)]
    check tablesOf(all, @["a", "b"]) == @["effort", "terrain"]
    check tablesOf(all, @["c", "start"]).len == 0
  test "a value is a key of --sort, by its name":
    let k = values[1].key
    check k.name == "gain" and not k.prefixed and k.sql.text == "t.gain"
    check sortingOf(values.mapIt(it.key), @["gain"]).isSome
  test "a range option: read by the quantity, a bare number asked about, latest and previous":
    let spec = Spec[State](
      modes: @[oOnly: mode("[--gain RANGE] [--efforts RANGE]", ~"x")],
      opts: @[rangeOption[State](values[1], take), rangeOption[State](values[2], take)],
    )
    proc parse(args: varargs[string]): Parsed[seq[ValueRange]] =
      parseModes(@args, spec, State(values: values), finish)

    let r = parse("--gain", "100m..", "--efforts", "2..5")
    check r.kind == pkOk
    check r.params[0].spread.range == NumRange(lo: some 100.0)
    check r.params[1].spread.range == NumRange(lo: some 2.0, hi: some 5.0)
    let bare = parse("--gain", "100..")
    check bare.kind == pkUnit and bare.fix.args == @["--gain", "100m.."]
    check parse("--efforts", "2..5km").kind == pkProblem
    check parse("--gain", "latest~10%").params[0].spread.refers == rfLatest
    check parse("--gain", "500m..100m").why.plainText.contains("backwards")
  test "a range is one comparison, both ends bound":
    let q = rangeSql(values[1].sql, "g", NumRange(lo: some 100.0))
    check q.text == " and (t.gain) between :gLo and :gHi"

suite "values: the real registry":
  test "each is named once within its subject (that the subject is registered: test_subjects)":
    let all = extensions.get(valuePoint)
    for s in extensions.get(subjectPoint).mapIt(it.name):
      let names = valuesOf(all, s).mapIt(it.name)
      check names.deduplicate.len == names.len
  test "the activities have their distance, active and elapsed time":
    check valuesOf(extensions.get(valuePoint), "activities").mapIt(it.name)[0 .. 2] ==
      @["distance", "active", "elapsed"]
    let names = valuesOf(extensions.get(valuePoint), "activities").mapIt(it.name)
    for name in ["speed", "max-speed", "heart-rate", "max-heart-rate", "impulse"]:
      check name in names

suite "quantity: a time and the speed it makes":
  test "the time to the second and the average speed; no time, no speed":
    check timeOver(12_450, 1793).text == "29m53s@25.0kmh"
    check timeOver(100, 0).text == "0s@-"

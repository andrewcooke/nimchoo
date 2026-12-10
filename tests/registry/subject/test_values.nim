## The values of a subject's things (registry/subject/values.nim) and their quantities (library/ui/quantity.nim).

import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[extension, line, markup]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/db/sqltext
import nimchoo/pkg/registry/subject/[sort, subjects, values]
from nimchoo/registry import extensions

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
  test "a heading carries the unit when the cells are bare numbers; a time keeps its own":
    check heading(quDistance, "distance") == "distance/km"
    check heading(quHeight, "ascent") == "ascent/m"
    check heading(quGradient, "gradient") == "gradient/%"
    check heading(quDuration, "active") == "active"
    check heading(quCount, "efforts") == "efforts"
    check heading(quSpeed, "speed") == "speed/kmh" and
      heading(quHeartRate, "heart-rate") == "heart-rate/bpm"
  test "a cell is the number in the heading's unit; a total carries the unit":
    check cell(quDistance, 102650.0) == "102.7" and
      total(quDistance, 102650.0) == "102.7km"
    check cell(quHeight, 1234.4) == "1,234" and total(quHeight, 1234.4) == "1,234m"
    check cell(quDuration, 5400.0) == "1h30m" and total(quDuration, 5400.0) == "1h30m"
    check cell(quDuration, 6650.0) == "1h51m" # (to the minute from an hour)
    check cell(quExactDuration, 6650.0) == "1h50m50s" and
      total(quExactDuration, 6650.0) == "1h50m50s" # (a climb's time: to the second)
    check cell(quGradient, 5.55) == "5.5" or cell(quGradient, 5.55) == "5.6"
    check total(quGradient, 5.0) == "5.0%"
    check cell(quCount, 12.0) == "12" and total(quCount, 1200.0) == "1,200"
    check cell(quSpeed, 21.54) == "21.5" and total(quSpeed, 70.0) == "70.0kmh"
    check cell(quHeartRate, 131.4) == "131" and total(quHeartRate, 192.0) == "192bpm"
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
    check totalText(value("distance", quDistance, shown = true), 58_144_300.0, 3, 3) ==
      "58,144.3km"
    check totalText(value("ascent", quHeight), 718642.0, 3, 3) == "ascent 718,642m"
    check totalText(value("max-speed", quSpeed), 62.1, 3, 3) == "max speed 62.1kmh"
  test "a total of only some of the rows says of how many":
    check totalText(value("ascent", quHeight), 718642.0, 1118, 1122) ==
      "ascent 718,642m (of 1,118)"
  test "the totals follow the count after a semicolon; none, nothing":
    check totalsTail(@["1.0km", "ascent 2m"]) == "; 1.0km, ascent 2m"
    check totalsTail(@[]) == ""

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
  test "the tasks the values used read the work of: each once, and none for the others":
    var a = value("a", quCount)
    a.needs = @["climb-names"]
    var b = value("b", quCount)
    b.needs = @["climb-names", "terrain"]
    let all = @[a, b, value("c", quCount)]
    check tasksOf(all, @["a", "b"]) == @["climb-names", "terrain"]
    check tasksOf(all, @["c", "start"]).len == 0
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

import std/[options, sets, unittest]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time

suite "library: readings":
  test "each reading has a name of its own, a title and a unit":
    var names: HashSet[string]
    for rd in Reading:
      checkpoint $rd
      check rd.name.len > 0 and rd.name notin names
      check rd.title.len > 0 and rd.unit.len > 0
      names.incl rd.name

suite "readings: samples":
  test "the value at an instant is on the line between those either side; none outside them":
    let some3: seq[Sample] =
      @[(UnixTime(0), 0.0), (UnixTime(10), 100.0), (UnixTime(20), 300.0)]
    check some3.at(0.0) == some(0.0) and some3.at(5.0) == some(50.0)
    check some3.at(10.0) == some(100.0) and some3.at(15.0) == some(200.0)
    check some3.at(20.0) == some(300.0)
    check some3.at(-0.5).isNone and some3.at(20.5).isNone
    check newSeq[Sample]().at(0.0).isNone

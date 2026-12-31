import std/[json, math, sequtils, tables, unittest]
import nimchoo/core/extension
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/library/time/time
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/view/map/lines
from nimchoo/registry import extensions

func ride(kms: varargs[float]): seq[Sample] =
  ## A reading of the distance each ten seconds.
  for i, km in kms:
    result.add (UnixTime(10 * i), 1000.0 * km)

suite "map lines: values along the distance":
  test "a value is put at the distance ridden by its time, and those nearest one step are averaged":
    let along = ride(0.0, 0.02, 0.04)
    check sampled(
      along,
      [(UnixTime(0), 1.0), (UnixTime(5), 2.0), (UnixTime(10), 3.0), (UnixTime(20), 5.0)],
    ) == @[1.0, 2.0, 3.0, 4.0, 5.0]
    check sampled(
      ride(0.0, 0.0, 0.01),
      [(UnixTime(0), 1.0), (UnixTime(10), 3.0), (UnixTime(20), 7.0)],
    ) == @[2.0, 7.0] # (standing still is one place)
  test "a short gap is drawn across, a long one is a break; a value outside the distances is left out":
    let along = ride(0.0, 0.05, 0.30)
    let got = sampled(
      along,
      [
        (UnixTime(-5), 9.0),
        (UnixTime(0), 0.0),
        (UnixTime(10), 5.0),
        (UnixTime(20), 7.0),
        (UnixTime(99), 9.0),
      ],
    )
    check got.len == 31
    check got[0 .. 5].mapIt(round(it, 6)) == @[0.0, 1.0, 2.0, 3.0, 4.0, 5.0]
    check got[6 .. 29].allIt(it.isNaN) and got[30] == 7.0
  test "with no distance there is nothing; with no value, no value anywhere":
    check sampled([], [(UnixTime(0), 1.0)]).len == 0
    check sampled(ride(0.0, 0.02), []).allIt(it.isNaN)
  test "a wider step averages what is nearest it, leaving out what is missing":
    check coarsened([1.0, 2.0, 3.0, 4.0, 5.0], 1) == @[1.0, 2.0, 3.0, 4.0, 5.0]
    check coarsened([1.0, 3.0, NaN, 5.0, 7.0], 2) == @[2.0, 4.0, 6.0]
    check coarsened([NaN, NaN, NaN], 2).allIt(it.isNaN)
  test "the step is 1, 2, 5, 10 ... times the finest, the least that keeps to the most values":
    check stepsFor(0) == 1 and stepsFor(mostValues) == 1
    check stepsFor(2 * mostValues) == 2 and stepsFor(3 * mostValues) == 5
    check stepsFor(9 * mostValues) == 10 and stepsFor(15 * mostValues) == 20
    check stepsFor(120 * mostValues) == 200
  test "the file has a row of distances, then a row a thing, an empty place where there is no value":
    check linesCsv([(7'i64, @[1.0, NaN, 2.26]), (3'i64, @[143.0])]) ==
      "thing,0.00,0.01,0.02\n7,1,,2.3\n3,143\n"
    check linesCsv([]) == "thing\n"

func at(t: int, lat, lon: float): Coord =
  Coord(t: UnixTime(t), lat: lat, lon: lon)

suite "map lines: the path":
  test "it is the corners, each with its distance, and three empty places where it breaks":
    let along = ride(0.0, 0.1, 0.2, 0.3)
    check corners(along, @[@[at(0, 0, 0), at(10, 0, 0.001), at(20, 0, 0.002)]]) ==
      "0.000,0.00000,0.00000,0.200,0.00000,0.00200" # (the middle one is no corner)
    check corners(along, @[@[at(0, 0, 0), at(10, 0.001, 0.001), at(20, 0, 0.002)]]) ==
      "0.000,0.00000,0.00000,0.100,0.00100,0.00100,0.200,0.00000,0.00200"
    check corners(along, @[@[at(5, 0, 0)], @[at(25, 0, 1)]]) ==
      "0.050,0.00000,0.00000,,,,0.250,0.00000,1.00000"
  test "positions outside the distances are left out; with none left there is nothing":
    check corners(ride(0.0, 0.1), @[@[at(-5, 9, 9)], @[at(0, 0, 0), at(99, 9, 9)]]) ==
      "0.000,0.00000,0.00000"
    check corners([], @[@[at(0, 0, 0)]]) == "" and corners(ride(0.0, 0.1), @[]) == ""

suite "map lines: the places selected":
  test "each has its gates and where things were on it, along them; what is outside the distances is left out":
    func on(thing: int64, start, finish: float): Stretch =
      Stretch(thing: thing, start: start, finish: finish)

    let along = {7'i64: ride(0.0, 0.1, 0.3), 8'i64: ride(0.0, 1.0)}.toTable
    let made = parseJson(
      placesJson(
        [
          Place(
            id: 2,
            kind: "climbs",
            name: "Cerro, \"el\"",
            gates: @[[(-70.1234567, -33.5), (-70.0, -33.0)]],
            stretches: @[on(7, 15, 20)],
          ),
          Place(
            id: 1,
            kind: "climbs",
            name: "a",
            stretches: @[on(7, 2.5, 10), on(8, 0, 10), on(8, 5, 10.5), on(9, 0, 10)],
          ),
            # (an instant before the last one read; one after the end; a thing with no distances)
          Place(id: 3, kind: "climbs", name: "b", stretches: @[on(9, 0, 10)]),
        ],
        along,
      )
    )
    check made.mapIt((it["id"].getStr, it["name"].getStr)) ==
      @[("2", "Cerro, \"el\""), ("1", "a")]
    check $made[0]["gates"] == "[[[-70.123457,-33.5],[-70.0,-33.0]]]"
    check $made[0]["on"] == "[[7,0.2,0.3]]"
    check $made[1]["on"] == "[[7,0.025,0.1],[8,0.0,1.0]]"

suite "map lines: those of the program":
  test "one of each but the values, of which two are shown at first and one is the time; each name is its own":
    let all = extensions.get(mapLinePoint)
    for kind in LineKind:
      if kind != lnValue:
        check all.countIt(it.kind == kind) == 1
    check all.allIt(isWord(it.name)) # (else the page cannot ask for it)
    check all.mapIt(it.name).deduplicate.len == all.len
    check all.filterIt(it.kind == lnPath)[0].name == pathName
    check all.filterIt(it.kind == lnPlaces)[0].name == placesName
    check all.allIt(it.kind != lnValue or it.title.len > 0)
    check all.countIt(it.kind == lnValue and it.shown) == 2
    check all.countIt(
      it.kind == lnValue and it.name == timeName and it.unit == "s" and it.fromPlace
    ) == 1

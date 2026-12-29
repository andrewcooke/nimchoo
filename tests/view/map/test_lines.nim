import std/[math, sequtils, unittest]
import nimchoo/core/extension
import nimchoo/pkg/view/map/[frames, lines]
from nimchoo/registry import extensions

func ride(kms: varargs[float]): seq[LinePoint] =
  ## A distance reading each ten seconds.
  for i, km in kms:
    result.add (int64(10 * i), km)

suite "map lines: values along the distance":
  test "a value is put at the distance ridden by its time, and those nearest one step are averaged":
    let along = ride(0.0, 0.02, 0.04)
    check sampled(along, [(0'i64, 1.0), (5'i64, 2.0), (10'i64, 3.0), (20'i64, 5.0)]) ==
      @[1.0, 2.0, 3.0, 4.0, 5.0]
    check sampled(ride(0.0, 0.0, 0.01), [(0'i64, 1.0), (10'i64, 3.0), (20'i64, 7.0)]) ==
      @[2.0, 7.0] # (standing still is one place)
  test "a short gap is drawn across, a long one is a break; a value outside the distances is left out":
    let along = ride(0.0, 0.05, 0.30)
    let got = sampled(
      along, [(-5'i64, 9.0), (0'i64, 0.0), (10'i64, 5.0), (20'i64, 7.0), (99'i64, 9.0)]
    )
    check got.len == 31
    check got[0 .. 5].mapIt(round(it, 6)) == @[0.0, 1.0, 2.0, 3.0, 4.0, 5.0]
    check got[6 .. 29].allIt(it.isNaN) and got[30] == 7.0
  test "with no distance there is nothing; with no value, no value anywhere":
    check sampled([], [(0'i64, 1.0)]).len == 0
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

suite "map lines: those of the program":
  test "a subject with lines has one distance, and at least two are shown; no line has the name of a frame":
    let all = extensions.get(mapLinePoint)
    check all.len > 0
    for subject in all.mapIt(it.subject).deduplicate:
      checkpoint subject
      let mine = all.filterIt(it.subject == subject)
      check mine.countIt(it.along) == 1
      check mine.countIt(it.shown) == 2
      let names =
        mine.mapIt(it.name) &
        extensions.get(mapFramePoint).filterIt(it.subject == subject).mapIt(it.name)
      check names.deduplicate.len == names.len

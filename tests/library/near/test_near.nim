import std/[options, strutils, unittest]
import nimchoo/pkg/library/near/near
import nimchoo/pkg/library/ui/units
import nimchoo/pkg/library/args/args

func problemText(p: Problem): string =
  if p.isSome: p.get.plainText else: ""

suite "near: a point, a place or a reference, and the radius":
  test "a position, or a place's name; latest and previous only where there is a latest":
    check parseLocus("38.72,-9.14").get ==
      Locus(kind: loPoint, at: (lon: -9.14, lat: 38.72))
    check parseLocus(" Lo Barnechea ").get == Locus(kind: loName, name: "Lo Barnechea")
    check parseLocus("25 de Mayo").get == Locus(kind: loName, name: "25 de Mayo")
    check parseSpot("Latest").get.kind == spLatest
    check parseSpot("PREVIOUS").get.kind == spPrevious
    check parseLocus("latest").get == Locus(kind: loName, name: "latest")
    check parseSpot("Providencia").get ==
      Spot(kind: spLocus, locus: Locus(kind: loName, name: "Providencia"))
  test "what is only numbers is a position written wrongly":
    for bad in ["", "38.7", "1x,2", "91,0", "-5", "+1,2,3", "1 2"]:
      check parseSpot(bad).isNone
  test "the radius is a distance with its unit, more than zero":
    var w: Where[Locus]
    check takeRadius(w, "3km").problemText == "" and w.radius == some(Distance(3000.0))
    check takeRadius(w, "500m").problemText == "" and w.radius == some(Distance(500.0))
    for bad in ["3", "0km", "-1km", "nankm", "3mi", ""]:
      var x: Where[Spot]
      check takeRadius(x, bad).problemText.contains("cannot read the radius")
      check x.radius.isNone
  test "each has its own default radius":
    check startKm(none(Distance)) == 10.0 and passKm(none(Distance)) == 1.0
    check startKm(some(Distance(2500.0))) == 2.5 and
      passKm(some(Distance(2500.0))) == 2.5
  test "a radius alone is from latest (for the activities: the others' modes refuse it)":
    var w = Where[Spot](radius: some(Distance(3000.0)))
    w.settle()
    check w.start.get.kind == spLatest
    var y = Where[Spot](radius: some(Distance(3000.0)), passes: parseSpot("a"))
    y.settle()
    check y.start.isNone
  test "the help says what is searched, and has latest only where it is allowed":
    check nearHelp("the climbs", false)[0].plainText.startsWith("the climbs that start")
    check "latest" notin nearHelp("the climbs", false)[0].plainText
    check "latest" in nearHelp("activities", true)[0].plainText
    check "10km" in nearHelp("activities", true)[0].plainText
    check "1km" in nearHelp("activities", true)[1].plainText

suite "near: the note of a search near a point":
  test "the radius as it would be typed, and how the point was chosen":
    check nearNote(false, -33.4362, -70.609, "", 10.0) ==
      "starting near -33.4362,-70.6090, within 10km"
    check nearNote(true, -33.4362, -70.609, "Santiago", 0.5) ==
      "passing near -33.4362,-70.6090 (Santiago), within 500m"
    check radiusText(1.5) == "1.5km"

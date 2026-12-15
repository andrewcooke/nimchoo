## Finding the segments (segments/work.nim) in made-up rides along one road on the equator (support/climbdata), and naming
## them (segments/naming.nim) by roads from tiles made by hand (support/tilemake) on a made-up network.

import std/[math, options, os, sequtils, tables, unittest]
import nimchoo/core/[extension, globals, ids]
import nimchoo/pkg/library/geo/position
import nimchoo/pkg/library/ui/[style, vocabulary]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/resource/download/[handle, sources]
import nimchoo/pkg/spine/importer/after
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/reference/names/countries
import nimchoo/pkg/reference/roads/roads
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/activity/climbs/chosen as climbsChosen
import nimchoo/pkg/activity/sectors/efforts
import nimchoo/pkg/activity/segments/[chosen, detect, imported, naming, work]
from nimchoo/registry import extensions
import ../../support/[climbdata, climbrows, env, shims, tilemake, userdata]
from ../../support/namesdata import envOf, mapBuild, Net

proc flat(
    s: Session,
    n: int,
    xs: seq[float],
    first = 0,
    northM = 0.0,
    breaksAfter: seq[int] = @[],
) =
  ## `n` rides along the road, without heights (no climbs).
  for i in first ..< first + n:
    addRide(
      s,
      "default",
      "r" & $i,
      1_000_000 + 100_000 * i,
      5.0,
      xs,
      withAltitude = false,
      withTerrain = false,
      northM = northM,
      breaksAfter = breaksAfter,
    )

func westbound(speed: float, from0 = -500.0, to0 = 6500.0): seq[float] =
  var x = to0
  while x >= from0:
    result.add x
    x -= speed

proc findAll(s: Session): Found =
  discard ensureEfforts(s)
  ensureSegments(s)

suite "segments: finding them":
  test "ten rides along a road make a segment, matched to them all; it is looked at once":
    let s = fresh("segments-ten")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0))
    let found = findAll(s)
    check found.segments == 1 and found.efforts == 10 and found.chains == 1
    check s.count("segment") == 1 and s.count("segment_chain") == 1
    let length = s.db.scalar(float, "select length_m from sector")
    check length > 6000 and length < 7000
      # (cut where it leaves the first cell, 200 m in, and enters the last)
    check s.db.scalar(int, "select n_passes from segment") == 10
    check s.db.scalar(
      int,
      "select count(*) from segment where lead_in is not null and lead_out is not null",
    ) == 1
    check findAll(s).chains == 0
    # (a new ride is matched to the segment as any is to a sector)
    flat(s, 1, eastbound(5.0), first = 10)
    check findAll(s).chains == 0 and s.count("effort") == 11

  test "three rides make a segment (the lowest limit of the ladder); two do not":
    check ladder[^1] == 3
    let s = fresh("segments-three")
    defer:
      s.close()
    flat(s, 2, eastbound(5.0))
    check findAll(s) == Found()
    flat(s, 1, eastbound(5.0), first = 2)
    let found = findAll(s)
    check found.segments == 1 and found.efforts == 3 and found.chains == 1

  test "a road ridden more replaces the segment it was when ridden less; a retired one stays":
    for retired in [false, true]:
      let s = fresh("segments-replaced-" & $retired)
      defer:
        s.close()
      flat(s, 3, eastbound(5.0, -500.0, 4000.0))
      let weak = findAll(s)
      check weak.segments == 1 and weak.replaced == 0
      check s.db.scalar(int, "select min_rides from segment") == ladder[^1]
      if retired:
        s.db.execute("update sector set retired = 1")
      flat(s, 20, eastbound(5.0), first = 3)
        # (along it and on: 57 % of the road is the weak segment)
      let strong = findAll(s)
      if retired:
        check strong.segments == 0 and s.count("segment") == 1
      else:
        check strong.segments == 1 and strong.replaced == 1
        check s.count("segment") == 1
        check s.db.scalar(int, "select min_rides from segment") == ladder[0]
        check s.db.scalar(float, "select length_m from sector") > 6000
        check s.count("effort") == 20 # (the weak segment's efforts went with it)

  test "a road ridden both ways is a segment each way":
    let s = fresh("segments-both")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0))
    flat(s, 10, westbound(5.0), first = 10)
    let found = findAll(s)
    check found.segments == 2 and found.efforts == 20

  test "a chain along a climb is no segment":
    let s = fresh("segments-climb")
    defer:
      s.close()
    for i in 0 ..< 10:
      addRide(
        s,
        "default",
        "c" & $i,
        1_000_000 + 100_000 * i,
        5.0,
        eastbound(5.0, 500.0, 4500.0),
      )
    discard workOut(s)
    check s.count("climb") == 1
    let found = ensureSegments(s)
    check found.chains == 1 and found.segments == 0
    # (more rides along it make no new chain)
    flat(s, 10, eastbound(5.0, 500.0, 4500.0), first = 10)
    check findAll(s).chains == 0

  test "a chain whose rides all stop on it is looked at, and no segment":
    let s = fresh("segments-breaks")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0), breaksAfter = @[600])
    let found = findAll(s)
    check found.chains == 1 and found.segments == 0

const
  northM = 1000.0
    # (the rides are inside one tile: 14/8192/8191, from the equator and the meridian)
  (tx, ty) = (8192, 8191)

func unit(m: float): int =
  ## A distance in metres (east, or north from the equator) in the units of the tile's extent.
  int(m / (360.0 / 16384.0 / metre) * 4096.0)

proc named(s: Session, dl: Downloads): Named =
  ## The segments named, by the roads and names of `dl`.
  nameSegments(s, newRoads(s, dl), newNames(s, dl))

proc roadsTo(name: string, offline = false, route = false, park = false): Downloads =
  ## Roads on a made-up network: the road the rides go along, and two that cross it, one near each end of the segment,
  ## and a cycleway beside it that crosses at the start too; with `route`, a cycle route along the road; with `park`, a
  ## reserve over the whole tile of parks (zoom 10) that holds the rides.
  let net = Net()
  if route:
    let (east, north) = (
      2400.0 * metre * PI / 180 * 6378137.0, northM * metre * PI / 180 * 6378137.0
    ) # (web mercator, near enough at the equator)
    net.bodies[urlFor(routeTile, $(tx div 4) & "/" & $(ty div 4))] =
      """{"features":[{"properties":{"top_relations":[7]},"geometry":{"type":"LineString","coordinates":[[0,""" &
      $north & "],[" & $east & "," & $north & "]]}}]}"
    net.bodies[urlFor(routeNames, "7")] =
      """{"results":[{"id":7,"name":"Ruta del Río","group":"LOC"}]}"""
  if park:
    net.bodies[urlFor(mapTile, mapBuild & "/10/" & $(tx div 16) & "/" & $(ty div 16))] = tileBytes(
      @[
        layerBytes(
          "park",
          @["name", "class"],
          @[textValue("Reserva del Río"), textValue("nature_reserve")],
          @[
            TileFeature(
              kind: 3,
              tags: @[0, 0, 1, 1],
              geometry: ring(@[(0, 0), (4096, 0), (4096, 4096), (0, 4096)]),
            )
          ],
        )
      ]
    )
  let y = 4096 - unit(northM)
  let values = @[
    textValue("Main Road"),
    textValue("secondary"),
    textValue("First Street"),
    textValue("Last Street"),
    textValue("Main Road Cycleway"),
    textValue("cycleway"),
  ]
  func road(name, class: int, points: seq[(int, int)]): TileFeature =
    TileFeature(kind: 2, tags: @[0, name, 1, class], geometry: line(points))
  net.bodies[urlFor(mapTile, mapBuild & "/14/" & $tx & "/" & $ty)] = tileBytes(
    @[
      layerBytes(
        "transportation_name",
        @["name", "class"],
        values,
        @[
          road(0, 1, @[(0, y), (4096, y)]),
          road(2, 1, @[(unit(400), y - 500), (unit(400), y + 500)]),
          road(3, 1, @[(unit(2250), y - 500), (unit(2250), y + 500)]),
          road(4, 5, @[(0, y - 3), (unit(380), y - 3), (unit(400), y + 100)]),
        ],
      )
    ]
  )
  removeDir(dir / name)
  result = newDownloads(dir / name / "data", envOf(net), silent())
  result.offline = offline

suite "segments: naming them":
  test "a segment is named by the road along it and those crossing at its ends":
    let s = fresh("segments-named")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0, 300.0, 2350.0), northM = northM)
    check findAll(s).segments == 1
    let found = named(s, roadsTo("segments-named-roads"))
    check found.named == 1 and found.left == 0
    check s.db.scalar(string, "select name from sector") ==
      "Main Road: First Street → Last Street"
      # (not the cycleway beside the road, which crosses at the start too)
    check named(s, roadsTo("segments-named-roads")) == Named()

  test "a cycle route along a segment names it before the road, and is not taken for a road crossing":
    let s = fresh("segments-route")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0, 300.0, 2350.0), northM = northM)
    check findAll(s).segments == 1
    discard named(s, roadsTo("segments-route-roads", route = true))
    check s.db.scalar(string, "select name from sector") ==
      "Ruta del Río: First Street → Last Street"

  test "a segment with nothing near it is named by where it is, and one whose roads cannot be had waits":
    let s = fresh("segments-unnamed")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0, 300.0, 2350.0), northM = 3000.0) # (a tile with no roads)
    check findAll(s).segments == 1
    check named(s, roadsTo("segments-unnamed-off", offline = true)).left == 1
    check s.db.scalar(Option[string], "select name from sector").isNone
    check named(s, roadsTo("segments-unnamed-roads")).named == 1
    let name = s.db.scalar(string, "select name from sector")
    check parsePosition(name).isSome and abs(parsePosition(name).get.lat - 0.027) < 0.001
      # (3 km north of the equator)

  test "a segment with no road along it is named by the park it is in":
    let s = fresh("segments-park")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0, 300.0, 2350.0), northM = 3000.0) # (a tile with no roads)
    check findAll(s).segments == 1
    check named(s, roadsTo("segments-park-roads", park = true)).named == 1
    check s.db.scalar(string, "select name from sector") == "Reserva del Río"

suite "segments: the selection, the subject and after an import":
  let ctx = quietContext(Globals(offline: true))

  test "the points have the contributions":
    check extensions.get(afterImportPoint).anyIt(it.failed == selectNewSegments.failed)
    check extensions.get(subjectPoint).anyIt(it.name == "segments")

  test "the segments of the new activities are the segments selection, in the selection's style; the climbs' is kept":
    let s = fresh("segments-imported")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0))
    check findAll(s).segments == 1
    let segment = s.db.scalar(int64, "select sector_id from segment")
    let rides = s.db.query(ActivityId, "select id from activity order by id")
    check segmentsOfActivities(s, rides) == @[segment]
    s.db.execute("insert into sector(length_m) values (1000)")
    s.db.climbOfLast(50.0, 5.0)
    let climb = s.db.scalar(int64, "select max(id) from sector")
    s.replaceClimbSelection(@[climb])
    let said = selectNewSegments.run(s, rides[0 .. 1], ctx)
    check chosenSegments(s) == @[segment]
    check said.len == 1 and said[0].text == "selected the segment of the new activities"
    check said[0].style == selectedStyle
    check chosenClimbs(s) == @[climb] # (kept)
    flat(s, 1, eastbound(5.0), first = 10, northM = 3000.0) # (along no segment)
    let away = s.db.scalar(ActivityId, "select max(id) from activity")
    discard findAll(s)
    check selectNewSegments.run(s, @[away], ctx)[0].text ==
      "selected no segments (the new activities rode none)"
    check chosenSegments(s).len == 0
    check selectNewSegments.run(s, @[], ctx).len == 0 # (an import that added nothing)
    check chosenSegments(s).len == 0 and chosenClimbs(s) == @[climb]

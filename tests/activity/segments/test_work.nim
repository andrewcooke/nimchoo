## Finding the segments (segments/work.nim) in made-up rides along one road on the equator (support/climbdata), and
## naming them (segments/naming.nim) by roads from tiles made by hand (support/tilemake) on a made-up network.

import std/[math, options, os, sequtils, strutils, tables, unittest]
import nimchoo/core/[errors, extension, globals, ids, markup]
import nimchoo/pkg/library/geo/[cells, position]
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/resource/download/[handle, sources]
import nimchoo/pkg/spine/importer/[after, retired]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/reference/names/countries
import nimchoo/pkg/reference/roads/roads
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/registry/upkeep/step
import nimchoo/pkg/activity/climbs/sectorkind as climbsKind
import nimchoo/pkg/activity/sectors/[chosen, edit, efforts, imported]
import nimchoo/pkg/activity/segments/[detect, naming, sectorkind, work]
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

func viaStreets(
    i: int, northM: float, firstM = 400.0, lastM = 2250.0
): tuple[xs, ys: seq[float]] =
  ## A ride that comes in along First Street (`firstM` east; from the north or the south, by `i`), goes along Main Road
  ## (`northM`) and leaves along Last Street (`lastM` east; north or south): the rides come together at one junction
  ## and part at the other.
  let inSide = if i mod 2 == 0: 1.0 else: -1.0
  let outSide = if i div 2 mod 2 == 0: 1.0 else: -1.0
  for d in countdown(300, 5, 5):
    result.xs.add firstM
    result.ys.add northM + inSide * float(d)
  for x in eastbound(5.0, firstM, lastM):
    result.xs.add x
    result.ys.add northM
  for d in countup(5, 300, 5):
    result.xs.add lastM
    result.ys.add northM + outSide * float(d)

proc viaStreets(s: Session, n: int, northM: float, firstM = 400.0, lastM = 2250.0) =
  ## `n` rides `viaStreets`, without heights.
  for i in 0 ..< n:
    let (xs, ys) = viaStreets(i, northM, firstM, lastM)
    addRide(
      s,
      "default",
      "j" & $i,
      1_000_000 + 100_000 * i,
      5.0,
      xs,
      withAltitude = false,
      withTerrain = false,
      ys = ys,
    )

func westbound(speed: float, from0 = -500.0, to0 = 6500.0): seq[float] =
  var x = to0
  while x >= from0:
    result.add x
    x -= speed

proc findAll(s: Session): Found =
  discard ensureEfforts(s)
  ensureSegments(s)

proc paths(s: Session): seq[string] =
  ## The paths of the segments, in order.
  s.db.query(string, "select path from segment order by path")

suite "segments: finding them":
  test "ten rides along a road make a segment, matched to them all; it is made once":
    let s = fresh("segments-ten")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0))
    let found = findAll(s)
    check found.made == 1 and found.efforts == 10 and sum(found.unmade) == 0 and
      found.dropped == 0
    check s.count("segment") == 1 and s.count("segment_unmade") == 0
    let length = s.db.scalar(float, "select length_m from sector")
    check length > 6000 and length < 7000
      # (cut where it leaves the first cell, up to 400 m in, and enters the last)
    check s.db.scalar(
      int,
      "select count(*) from segment where lead_in is not null and lead_out is not null",
    ) == 1
    check findAll(s) == Found()
    # (a new ride is matched to the segment as any is to a sector, and changes nothing else)
    flat(s, 1, eastbound(5.0), first = 10)
    check findAll(s) == Found() and s.count("effort") == 11

  test "three rides make a segment (the least of the ladder); two do not":
    check ladder[^1] == 3
    let s = fresh("segments-three")
    defer:
      s.close()
    flat(s, 2, eastbound(5.0))
    check findAll(s) == Found()
    flat(s, 1, eastbound(5.0), first = 2)
    let found = findAll(s)
    check found.made == 1 and found.efforts == 3

  test "a segment starts where the rides come together and finishes where they part, a little inside, not at the cells' edges":
    let s = fresh("segments-junctions")
    defer:
      s.close()
    viaStreets(s, 10, 0.0, 217.0, 2389.0) # (junctions in the middle of their cells)
    check findAll(s).made == 1
    let (start, finish) = s.db.scalar(
      tuple[start, finish: float],
      "select X(StartPoint(route)), X(EndPoint(route)) from sector",
    )
    check abs(start / metre - 267.0) < 25.0 and abs(finish / metre - 2339.0) < 25.0
      # (50 m inside the junctions, give or take the 25 m within which rides that have just parted still agree)
    let first = bounds(coarsen(cellOf(217.0 * metre, 0.0).get, bits), bits)
    let last = bounds(coarsen(cellOf(2389.0 * metre, 0.0).get, bits), bits)
    check abs(first.east / metre - 267.0) > 100.0 and
      abs(last.west / metre - 2339.0) > 100.0 # (the cells' edges, where the ends were)

  test "a road ridden both ways is a segment each way":
    let s = fresh("segments-both")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0))
    flat(s, 10, westbound(5.0), first = 10)
    let found = findAll(s)
    check found.made == 2 and found.efforts == 20

  test "a path along a climb is no segment, and is tried again only when more rides go along it":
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
    check found.unmade == [unNotWhole: 0, unShort: 0, unAlong: 1, unFewRides: 0] and
      found.made == 0
    check s.db.scalar(int, "select n_rides from segment_unmade") == 10
    check ensureSegments(s) == Found()
    flat(s, 10, eastbound(5.0, 500.0, 4500.0), first = 10)
    check findAll(s).unmade[unAlong] == 1
    check s.db.scalar(int, "select n_rides from segment_unmade") == 20

  test "a path whose rides all stop on it is no segment":
    let s = fresh("segments-breaks")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0), breaksAfter = @[600])
    let found = findAll(s)
    check found.unmade == [unNotWhole: 1, unShort: 0, unAlong: 0, unFewRides: 0] and
      found.made == 0

  test "a segment whose path is no longer chosen is deleted, and made again when it is":
    let s = fresh("segments-dropped")
    defer:
      s.close()
    flat(s, 3, eastbound(5.0))
    check findAll(s).made == 1
    let short = paths(s)
    # five rides further along the road: the three rides' path is part of theirs, held by more, and no longer chosen
    flat(s, 5, eastbound(5.0, -500.0, 9500.0), first = 3)
    let found = findAll(s)
    check found.made == 1 and found.dropped == 1
    check s.count("segment") == 1 and paths(s) != short
    let longer = s.db.query(ActivityId, "select id from activity order by id")[3 .. 7]
    check s.setRetired(longer, true).len == 5
    let back = findAll(s)
    check back.made == 1 and back.dropped == 1 and paths(s) == short

  test "the same rides make the same segments, in one import or in two":
    let once = fresh("segments-once")
    let twice = fresh("segments-twice")
    defer:
      once.close()
      twice.close()
    flat(twice, 3, eastbound(5.0))
    discard findAll(twice)
    for s in [once, twice]:
      if s == once:
        flat(s, 3, eastbound(5.0))
      flat(s, 5, eastbound(5.0, -500.0, 9500.0), first = 3)
      flat(s, 4, westbound(5.0), first = 8)
      discard findAll(s)
    check paths(once).len == 2 and paths(once) == paths(twice)

  test "a retired segment is kept when its path is no longer chosen, and not made again":
    let s = fresh("segments-retired")
    defer:
      s.close()
    flat(s, 3, eastbound(5.0))
    check findAll(s).made == 1
    let segment = s.db.scalar(int64, "select sector_id from segment")
    s.setRetired(segment, true)
    check findAll(s) == Found() # (still chosen: not made again)
    flat(s, 5, eastbound(5.0, -500.0, 9500.0), first = 3)
    let found = findAll(s)
    check found.made == 1 and found.dropped == 0
    check s.count("segment") == 2

  test "a segment named by hand is kept when its path is no longer chosen, and none is made along it":
    let s = fresh("segments-named")
    defer:
      s.close()
    flat(s, 3, eastbound(5.0))
    check findAll(s).made == 1
    let segment = s.db.scalar(int64, "select sector_id from segment")
    s.rename(segment, "My commute")
    flat(s, 5, eastbound(5.0, -500.0, 9500.0), first = 3)
    let found = findAll(s)
    check found.dropped == 0 and found.made == 0 and found.unmade[unAlong] == 1
    check s.db.query(string, "select name from sector") == @["My commute"]
    check s.count("effort") == 8
    # with a name of the program's again, it goes as any does
    s.setAuto(segment)
    check findAll(s).dropped == 1 and s.count("segment") == 0

  test "a path that another process makes meanwhile is not made twice":
    let s = fresh("segments-two")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0))
    flat(s, 10, westbound(5.0), first = 10)
    discard ensureEfforts(s)
    var other: Found
    proc meanwhile(done, total: int, soFar: Found) {.raises: [].} =
      if done == 1: # (between two of its transactions)
        try:
          other = ensureSegments(s)
        except StoreError:
          discard # (`other` says so)

    let found = ensureSegments(s, meanwhile)
    check found.made == 1 and other.made == 1 and s.count("segment") == 2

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

proc roadsTo(
    name: string,
    offline = false,
    route = false,
    park = false,
    failing: seq[string] = @[],
): Downloads =
  ## Roads on a made-up network: the road the rides go along, and two that cross it, one near each end of the segment,
  ## and a cycleway beside it that crosses at the start too; with `route`, a cycle route along the road; with `park`, a
  ## reserve over the whole tile of parks (zoom 10) that holds the rides.
  let net = Net(failing: failing)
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
    viaStreets(s, 10, northM)
    check findAll(s).made == 1
    let found = named(s, roadsTo("segments-named-roads"))
    check found.named == 1 and found.left == 0
    check s.db.scalar(string, "select name from sector") ==
      "Main Road: First Street → Last Street"
      # (not the cycleway beside the road, which crosses at the start too)
    check named(s, roadsTo("segments-named-roads")) == Named()

  test "naming says how far it has gone before each segment, from none done; with none to name, nothing":
    let s = fresh("segments-progress")
    defer:
      s.close()
    viaStreets(s, 10, northM)
    check findAll(s).made == 1
    let dl = roadsTo("segments-progress-roads")
    var told: seq[(int, int)]
    let progress = proc(done, total: int, soFar: Named) {.closure, raises: [].} =
      told.add (done, total)
    check nameSegments(s, newRoads(s, dl), newNames(s, dl), progress = progress).named ==
      1
    check told == @[(0, 1)]
    told = @[]
    discard nameSegments(s, newRoads(s, dl), newNames(s, dl), progress = progress)
    check told.len == 0

  test "a cycle route along a segment names it before the road, and is not taken for a road crossing":
    let s = fresh("segments-route")
    defer:
      s.close()
    viaStreets(s, 10, northM)
    check findAll(s).made == 1
    discard named(s, roadsTo("segments-route-roads", route = true))
    check s.db.scalar(string, "select name from sector") ==
      "Ruta del Río: First Street → Last Street"

  test "a segment with nothing near it is named by where it is, and one whose roads cannot be had waits":
    let s = fresh("segments-unnamed")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0, 300.0, 2350.0), northM = 3000.0) # (a tile with no roads)
    check findAll(s).made == 1
    check named(s, roadsTo("segments-unnamed-off", offline = true)).left == 1
    check s.db.scalar(Option[string], "select name from sector").isNone
    check named(s, roadsTo("segments-unnamed-roads")).named == 1
    let name = s.db.scalar(string, "select name from sector")
    check parsePosition(name).isSome and abs(parsePosition(name).get.lat - 0.027) < 0.001
      # (3 km north of the equator)

  test "a segment whose roads cannot be had is left for the next run, and the others are named":
    let s = fresh("segments-unreached")
    defer:
      s.close()
    viaStreets(s, 10, northM)
    flat(s, 10, eastbound(5.0, 300.0, 2350.0), first = 10, northM = 3000.0)
      # (a tile of its own, which fails)
    check findAll(s).made == 2
    let found = named(
      s,
      roadsTo("segments-unreached-roads", failing = @["/14/" & $tx & "/" & $(ty - 1)]),
    )
    check found.named == 1 and found.left == 0
    check found.unreached.len == 1 and "the connection was closed" in found.unreached[0]
    check s.db.query(Option[string], "select name from sector order by id") ==
      @[some("Main Road: First Street → Last Street"), none(string)]

  test "a segment with no road along it is named by the park it is in":
    let s = fresh("segments-park")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0, 300.0, 2350.0), northM = 3000.0) # (a tile with no roads)
    check findAll(s).made == 1
    check named(s, roadsTo("segments-park-roads", park = true)).named == 1
    check s.db.scalar(string, "select name from sector") == "Reserva del Río"

suite "segments: the selection, the subject and after an import":
  let
    ctx = quietContext(Globals(offline: true))
    selectNewSegments = selectNew(segmentKind, "rode none")

  test "the points have the contributions":
    check extensions.get(afterImportPoint).anyIt(it.failed == selectNewSegments.failed)
    check extensions.get(subjectPoint).anyIt(it.name == "segments")

  test "the segments of the new activities are the segments selection, in the selection's style; the climbs' is kept":
    let s = fresh("segments-imported")
    defer:
      s.close()
    flat(s, 10, eastbound(5.0))
    check findAll(s).made == 1
    let segment = s.db.scalar(int64, "select sector_id from segment")
    let rides = s.db.query(ActivityId, "select id from activity order by id")
    check ofActivities(s, segmentKind, rides) == @[segment]
    s.db.execute("insert into sector(length_m) values (1000)")
    s.db.climbOfLast(50.0, 5.0)
    let climb = s.db.scalar(int64, "select max(id) from sector")
    s.replaceSelection(climbKind, @[climb])
    let said = selectNewSegments.run(s, rides[0 .. 1], ctx)
    check chosenOf(s, segmentKind) == @[segment]
    check said.len == 1 and
      said[0].line == ~"selected the <select segment> of the new activities"
    check chosenOf(s, climbKind) == @[climb] # (kept)
    flat(s, 1, eastbound(5.0), first = 10, northM = 3000.0) # (along no segment)
    let away = s.db.scalar(ActivityId, "select max(id) from activity")
    discard findAll(s)
    check selectNewSegments.run(s, @[away], ctx)[0].text ==
      "selected no segments (the new activities rode none)"
    check chosenOf(s, segmentKind).len == 0
    check selectNewSegments.run(s, @[], ctx).len == 0 # (an import that added nothing)
    check chosenOf(s, segmentKind).len == 0 and chosenOf(s, climbKind) == @[climb]

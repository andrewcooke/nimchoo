## Roads (reference/roads): the tiles' roads kept in the cache, read from tiles made by hand (support/tilemake) on a
## made-up network, and what lies along a line and what crosses it.

import std/[math, options, os, sequtils, strutils, tables, unittest]
import nimchoo/core/errors
import nimchoo/pkg/library/geo/[box, geo, position]
import nimchoo/pkg/library/vectortile/vectortile
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/resource/download/[fetch, handle, sources]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/reference/roads/[roads, source, tilefile]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[shims, tilemake]

const
  build = "b1"
  (tx, ty) = (4977, 9817) # a tile of Santiago
  tileJson =
    """{"tilejson": "3.0.0", "tiles": ["https://tiles.openfreemap.org/planet/b1/{z}/{x}/{y}.pbf"]}"""

type Net = ref object
  bodies: Table[string, string]
  gets: seq[string]
  marked: seq[string]
    ## addresses whose answer is marked as the server marks an empty tile

proc envOf(net: Net): Env =
  result.fetcher.head = proc(url: string): Option[int64] {.closure, raises: [].} =
    none(int64)
  result.fetcher.get = proc(url: string): FetchResult {.closure, raises: [].} =
    net.gets.add url
    if url in net.bodies:
      let headers =
        if url in net.marked:
          @[(name: "x-ofm-debug", value: "empty tile")]
        else:
          @[]
      FetchResult(
        ok: true, status: 200, body: net.bodies.getOrDefault(url), headers: headers
      )
    else:
      FetchResult(ok: false, status: 404, message: "the server said 404")
  result.freeBytes = proc(dir: string): Option[int64] {.closure, raises: [].} =
    none(int64)

proc tileUrl(x, y: int): string =
  urlFor(mapTile, build & "/14/" & $x & "/" & $y)

proc newNet(): Net =
  result = Net()
  result.bodies[urlFor(mapTiles)] = tileJson
  result.bodies[tileUrl(tx, ty)] = roadsTile()

let top = getTempDir() / "nch-test-roads"

proc fresh(name: string): Session =
  removeDir(top / name)
  openSession(
    top / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

proc at(x, y: int): Position =
  ## A point of the tile, in the units of its extent.
  lonLat(14, tx, ty, 4096, (int32(x), int32(y)))

proc inTile(): Box =
  let (a, b) = (at(1000, 1000), at(3000, 3000))
  Box(minX: a.lon, minY: b.lat, maxX: b.lon, maxY: a.lat)

suite "roads: the file kept in the cache":
  test "roads are written and read back; a damaged file is none":
    let roads = @[
      Road(
        name: "Avenida Holanda",
        class: "secondary",
        points: @[(-70.6, -33.4), (-70.59, -33.41)],
      ),
      Road(
        name: "Ciclovía\tEl Rosal",
        class: "cycleway",
        points: @[(-70.5, -33.3), (-70.51, -33.31), (-70.52, -33.3)],
      ),
    ]
    let text = roadsText(roads, "some roads")
    check text.splitLines.len == 4 # (what was kept, the roads, and the last line ends)
    let back = parseRoads(text, "some roads").get
    check back[0] == roads[0]
    check back[1].name == "Ciclovía El Rosal" # (a tab would break the line)
    check parseRoads(roadsText(@[], "some roads"), "some roads").get.len == 0
    check parseRoads(text, "other roads").isNone # (kept otherwise: fetched again)
    check parseRoads("", "some roads").isNone
    for bad in [
      "minor\tX", "minor\tX\t-70.6,-33.4", "minor\tX\t-70.6;-33.4 -70.5,-33.3",
      "\tX\t1,2 3,4", "minor\tX\ta,b 1,2",
    ]:
      check parseRoads("kept\tsome roads\n" & bad, "some roads").isNone

suite "roads: the source":
  test "the build of the map is read from the TileJSON":
    check buildOf(tileJson) == some(build)
    check buildOf(
      """{"tiles": ["https://tiles.openfreemap.org/planet/20261214_190122_pt/{z}/{x}/{y}.pbf"]}"""
    ) == some("20261214_190122_pt")
    for bad in [
      "", "{", """{"tiles": []}""", """{"tiles": [3]}""",
      """{"tiles": ["https://elsewhere.org/planet/b1/{z}/{x}/{y}.pbf"]}""",
      """{"tiles": ["https://tiles.openfreemap.org/planet/../{z}/{x}/{y}.pbf"]}""",
    ]:
      check buildOf(bad).isNone

  test "only the named roads a bike rides are kept, with where they are":
    let roads = roadsOfTile(roadsTile(), tx, ty)
    check roads.mapIt(it.name) == @["Avenida Holanda", "Avenida Los Leones"]
    check roads[0].class == "secondary" and roads[0].points[0] == at(0, 0)
    let classes = @["name", "class", "subclass"]
    let values = @[
      textValue("X"),
      textValue("path"),
      textValue("cycleway"),
      textValue("footway"),
      textValue("aerialway"),
      textValue("motorway"),
      textValue("minor"),
    ]
    func road(tags: seq[int]): TileFeature =
      TileFeature(kind: 2, tags: tags, geometry: line([(0, 0), (10, 10)]))
    let tile = tileBytes(
      @[
        layerBytes(
          "transportation_name",
          classes,
          values,
          @[
            road(@[0, 0, 1, 1, 2, 2]), # a cycleway: kept
            road(@[0, 0, 1, 1, 2, 3]), # a footway
            road(@[0, 0, 1, 4]), # a cable car
            road(@[0, 0, 1, 5]), # a motorway: kept
            road(@[1, 6]), # a road with no name
            road(@[0, 0, 1, 6]), # a minor road: kept
          ],
        )
      ]
    )
    check roadsOfTile(tile, tx, ty).mapIt(it.class) == @[
      "cycleway", "motorway", "minor"
    ]

suite "roads: put in the database":
  test "a tile is fetched once, kept, and read from the cache for a new database; the TileJSON once a run":
    let net = newNet()
    let s = fresh("fetched")
    defer:
      s.close()
    let r = newRoads(s, newDownloads(top / "fetched" / "data", envOf(net), silent()))
    r.ensureRoads(inTile())
    check net.gets == @[urlFor(mapTiles), tileUrl(tx, ty)]
    check s.db.scalar(int, "select count(*) from road") == 2
    check s.db.scalar(int, "select count(*) from road_tile") == 1
    check fileExists(top / "fetched" / "data" / "roads" / "14" / $tx / ($ty & ".txt"))
    r.ensureRoads(inTile())
    check net.gets.len == 2 # (in the database)
    let again = fresh("fetched-again")
    defer:
      again.close()
    var d = newDownloads(top / "fetched" / "data", envOf(net), silent())
    d.offline = true
    newRoads(again, d).ensureRoads(inTile())
    check net.gets.len == 2 # (from the cache, with no network)
    check again.db.scalar(int, "select count(*) from road") == 2

  test "a tile that another process puts there while it is fetched is there once":
    let net = newNet()
    let s = fresh("meanwhile")
    defer:
      s.close()
    let other =
      newRoads(s, newDownloads(top / "meanwhile" / "other", envOf(net), silent()))
    var env = envOf(net)
    let get = env.fetcher.get
    env.fetcher.get = proc(url: string): FetchResult {.closure, raises: [].} =
      if url == tileUrl(tx, ty):
        try:
          other.ensureRoads(inTile())
        except StoreError, DownloadError:
          discard # (the count of the roads says so)
      get(url)
    newRoads(s, newDownloads(top / "meanwhile" / "data", env, silent())).ensureRoads(
      inTile()
    )
    check s.db.scalar(int, "select count(*) from road") == 2
    check s.db.scalar(int, "select count(*) from road_tile") == 1

  test "a tile not in the cache cannot be had offline; one that cannot be had is a DownloadError, and nothing is kept":
    let net = newNet()
    let s = fresh("offline")
    defer:
      s.close()
    var d = newDownloads(top / "offline" / "data", envOf(net), silent())
    d.offline = true
    expect OfflineError:
      newRoads(s, d).ensureRoads(inTile())
    check net.gets.len == 0
    net.bodies.del tileUrl(tx, ty)
    expect DownloadError:
      newRoads(s, newDownloads(top / "offline" / "data", envOf(net), silent()))
        .ensureRoads(inTile())
    check s.db.scalar(int, "select count(*) from road_tile") == 0
    net.bodies[tileUrl(tx, ty)] = "\xff\xff"
    expect DownloadError:
      newRoads(s, newDownloads(top / "offline" / "data", envOf(net), silent()))
        .ensureRoads(inTile())
    check not dirExists(top / "offline" / "data" / "roads")

  test "a tile the server marks as empty has no roads, and is kept as one with none; one empty and not marked fails":
    let net = newNet()
    net.bodies[tileUrl(tx, ty)] = ""
    let s = fresh("empty")
    defer:
      s.close()
    expect DownloadError:
      newRoads(s, newDownloads(top / "empty" / "data", envOf(net), silent()))
        .ensureRoads(inTile())
    check s.db.scalar(int, "select count(*) from road_tile") == 0
    net.marked.add tileUrl(tx, ty)
    let r = newRoads(s, newDownloads(top / "empty" / "data", envOf(net), silent()))
    r.ensureRoads(inTile())
    check s.db.scalar(int, "select count(*) from road_tile") == 1
    check s.db.scalar(int, "select count(*) from road") == 0
    let path = top / "empty" / "data" / "roads" / "14" / $tx / ($ty & ".txt")
    check parseRoads(readFile(path), roadsKept).get.len == 0

  test "a damaged file in the cache is fetched again":
    let net = newNet()
    let s = fresh("damaged")
    defer:
      s.close()
    let path = top / "damaged" / "data" / "roads" / "14" / $tx / ($ty & ".txt")
    createDir(path.parentDir)
    writeFile(path, "not roads")
    newRoads(s, newDownloads(top / "damaged" / "data", envOf(net), silent()))
      .ensureRoads(inTile())
    check net.gets.len == 2 and parseRoads(readFile(path), roadsKept).get.len == 2

suite "roads: along and across a line":
  test "a line that turns is searched along all of it: each road along it, by how much":
    let net = newNet()
    let s = fresh("turning")
    defer:
      s.close()
    newRoads(s, newDownloads(top / "turning" / "data", envOf(net), silent()))
      .ensureRoads(inTile())
    # down Avenida Los Leones (x = 100), then along Avenida Holanda (the top edge): its pieces' boxes, not its one box
    let (a, b, c) = (at(100, 3000), at(100, 5), at(3000, 5))
    let along = s.roadsAlong([a, b, c], 20.0)
    check along.mapIt(it.name) ==
      @["Avenida Los Leones", "Avenida Holanda"] # (the longer leg first)
    let legs =
      (haversine(a.lon, a.lat, b.lon, b.lat), haversine(b.lon, b.lat, c.lon, c.lat))
    check abs(along[0].metres / legs[0] - 1) < 0.02
    check abs(along[1].metres / legs[1] - 1) < 0.02

  test "the road along a line, and the one that crosses it nearest a point":
    let net = newNet()
    let s = fresh("along")
    defer:
      s.close()
    newRoads(s, newDownloads(top / "along" / "data", envOf(net), silent())).ensureRoads(
      inTile()
    )
    # Avenida Holanda runs along the top edge of the tile; Avenida Los Leones crosses it at x = 100
    let along = s.roadsAlong([at(500, 5), at(3000, 5)], 20.0)
    check along.mapIt(it.name) == @["Avenida Holanda"]
    let (a, b) = (at(500, 5), at(3000, 5))
    check abs(along[0].metres / haversine(a.lon, a.lat, b.lon, b.lat) - 1) < 0.01
      # (all of it: 1.25 km)
    check s.roadsAlong([at(500, 400), at(3000, 400)], 20.0).len == 0 # (200 m away)
    let crossing =
      s.roadMeeting([at(0, 5), at(1000, 5)], at(0, 5), 100.0, 20.0, ["Avenida Holanda"])
    check crossing == some("Avenida Los Leones")
    check s.roadMeeting(
      [at(0, 5), at(1000, 5)], at(1000, 5), 100.0, 20.0, ["Avenida Holanda"]
    ).isNone # (it crosses 500 m from that end)
    check s.roadMeeting(
      [at(500, 5), at(1000, 5)], at(500, 5), 400.0, 20.0, ["Avenida Holanda"]
    ).isNone # (the line does not reach it)

  test "the roads at a point, the nearest first; none beyond the limit":
    let s = fresh("near")
    defer:
      s.close()
    newRoads(s, newDownloads(top / "near" / "data", envOf(newNet()), silent()))
      .ensureRoads(inTile())
    # (Avenida Holanda along the top of the tile, Avenida Los Leones down it at 100; 1 unit is 0.5 m)
    check s.roadsNear(at(110, 60), 60.0) == @["Avenida Los Leones", "Avenida Holanda"]
    check s.roadsNear(at(110, 60), 10.0) == @["Avenida Los Leones"]
    check s.roadsNear(at(2000, 2000), 60.0).len == 0

  test "of the roads the line meets, crossing or turning off, the most important wins, then the nearest; those left out, and motorways, are not asked":
    let net = newNet()
    let values = @[
      textValue("Main"),
      textValue("minor"),
      textValue("Pasaje Uno"),
      textValue("Gran Avenida"),
      textValue("primary"),
      textValue("Otra Gran Avenida"),
      textValue("Autopista"),
      textValue("motorway"),
    ]
    func road(name, class: int, points: seq[(int, int)]): TileFeature =
      TileFeature(kind: 2, tags: @[0, name, 1, class], geometry: line(points))
    net.bodies[tileUrl(tx, ty)] = tileBytes(
      @[
        layerBytes(
          "transportation_name",
          @["name", "class"],
          values,
          @[
            road(0, 1, @[(0, 500), (4000, 500)]), # along the line
            road(2, 1, @[(150, 0), (150, 1000)]), # a minor street, nearest
            road(3, 4, @[(400, 0), (400, 1000)]), # a primary road, further
            road(5, 4, @[(600, 0), (600, 1000)]), # another, further still
            road(6, 7, @[(120, 0), (120, 1000)]), # a motorway, nearest: never a crossing
          ],
        )
      ]
    )
    let s = fresh("crossing")
    defer:
      s.close()
    newRoads(s, newDownloads(top / "crossing" / "data", envOf(net), silent()))
      .ensureRoads(inTile())
    let line = [at(100, 500), at(1000, 500)]
    check s.roadMeeting(line, at(100, 500), 400.0, 20.0, ["Main"]) ==
      some("Gran Avenida")
    check s.roadMeeting(line, at(100, 500), 400.0, 20.0, ["Main", "Gran Avenida"]) ==
      some("Otra Gran Avenida")
    check s.roadMeeting(line, at(100, 500), 100.0, 20.0, ["Main"]) == some("Pasaje Uno")
      # (the primary roads are too far)
    check s.roadMeeting(line, at(100, 500), 100.0, 20.0, ["Main", "Pasaje Uno"]).isNone
      # (only the motorway is left that near)
    let turning = [at(155, 0), at(155, 495), at(350, 495)]
      # (down beside Pasaje Uno, 3 m from it, and along Main: it never crosses Pasaje Uno)
    check s.roadMeeting(turning, at(300, 495), 400.0, 20.0, ["Main"]) ==
      some("Pasaje Uno")
    check s.roadMeeting(turning, at(300, 495), 400.0, 1.0, ["Main"]).isNone
      # (nor passes within a metre of it)

proc mercator(p: Position): string =
  ## A point in web mercator, as the route tiles give it: "[x,y]".
  let x = p.lon * PI / 180 * 6378137.0
  let y = ln(tan(PI / 4 + p.lat * PI / 360)) * 6378137.0
  "[" & $x & "," & $y & "]"

proc routeTileOf(pieces: seq[tuple[routes: seq[int], points: seq[Position]]]): string =
  var features: seq[string]
  for p in pieces:
    features.add """{"type":"Feature","properties":{"top_relations":[""" &
      p.routes.join(",") & "]" &
      ""","child_relations":[]},"geometry":{"type":"LineString","coordinates":[""" &
      p.points.mapIt(mercator(it)).join(",") & "]}}"
  """{"type":"FeatureCollection","features":[""" & features.join(",") & "]}"

suite "roads: cycle routes":
  # the tile of routes (zoom 12) that holds the map's tile; three routes along the line (500, 5) to (3000, 5): a
  # regional one and a local one all along it, an international one along a third of it
  let (rx, ry) = (tx div 4, ty div 4)
  let routesUrl = urlFor(routeTile, $rx & "/" & $ry)
  let namesUrl = urlFor(routeNames, "1,2,3")
  proc routesNet(): Net =
    result = newNet()
    result.bodies[routesUrl] = routeTileOf(
      @[(@[1, 2], @[at(400, 5), at(3100, 5)]), (@[3], @[at(500, 5), at(1300, 5)])]
    )
    result.bodies[namesUrl] = """{"results":[
      {"id":1,"name":"Ruta Regional","group":"REG"},{"id":2,"name":"Ciclovía Local","group":"LOC"},
      {"id":3,"name":"EuroVelo 99","group":"INT"}]}"""

  test "the routes along a line: the most local first, none along less than the share asked":
    let net = routesNet()
    let s = fresh("routes")
    defer:
      s.close()
    newRoads(s, newDownloads(top / "routes" / "data", envOf(net), silent()))
      .ensureRoutes(inTile())
    check s.routesAlong([at(500, 5), at(3000, 5)], 20.0, 0.5) ==
      @["Ciclovía Local", "Ruta Regional"]
    check s.routesAlong([at(500, 5), at(3000, 5)], 20.0, 0.3) ==
      @["Ciclovía Local", "Ruta Regional", "EuroVelo 99"]
    check s.routesAlong([at(500, 400), at(3000, 400)], 20.0, 0.1).len == 0 # (200 m away)
    check s.roadsAlong([at(500, 5), at(3000, 5)], 20.0).len == 0 # (the roads are apart)

  test "the routes of a tile are fetched once and kept: a new database reads them from the cache":
    let net = routesNet()
    let dir = top / "routes-kept" / "data"
    removeDir(dir)
    for name in ["routes-kept-1", "routes-kept-2"]:
      let s = fresh(name)
      newRoads(s, newDownloads(dir, envOf(net), silent())).ensureRoutes(inTile())
      check s.db.scalar(int, "select count(*) from cycle_route") == 3
      s.close()
    check net.gets == @[routesUrl, namesUrl]
    check fileExists(dir / "routes" / "12" / $rx / ($ry & ".txt"))

suite "roads: parks":
  # the tile of parks (zoom 10) that holds the map's tile; a reserve over the map's tile's top left quarter
  let (px, py) = (tx div 16, ty div 16)
  proc inParks(x, y: int): (int, int) =
    ## A point of the map's tile (zoom 14) in the units of the tile of parks.
    (((tx mod 16) * 4096 + x) div 16, ((ty mod 16) * 4096 + y) div 16)

  proc parksNet(): Net =
    result = newNet()
    let values =
      @[textValue("Reserva Uno"), textValue("nature_reserve"), textValue("Una Plaza")]
    result.bodies[urlFor(mapTile, build & "/10/" & $px & "/" & $py)] = tileBytes(
      @[
        layerBytes(
          "park",
          @["name", "class"],
          values,
          @[
            TileFeature(
              kind: 3,
              tags: @[0, 0, 1, 1],
              geometry: ring(
                @[
                  inParks(0, 0), inParks(2048, 0), inParks(2048, 2048), inParks(0, 2048)
                ]
              ),
            ),
            TileFeature(kind: 1, tags: @[0, 2, 1, 1], geometry: @[9'u64, 10, 10]),
              # (a label: a point, not kept)
          ],
        )
      ]
    )

  test "the park nearest a point: none in it but 0 m inside, how far outside, none beyond the limit":
    let net = parksNet()
    let s = fresh("parks")
    defer:
      s.close()
    newRoads(s, newDownloads(top / "parks" / "data", envOf(net), silent())).ensureParks(
      inTile()
    )
    check s.db.scalar(int, "select count(*) from park") == 1
    check s.nearestPark(at(1000, 1000), 500.0) == some(("Reserva Uno", 0.0))
    let near = s.nearestPark(at(2048 + 400, 1000), 500.0)
    check near.isSome and near.get.name == "Reserva Uno" and
      abs(near.get.metres - 195) < 10 # (400 units of 4096 of a tile 2 km across)
    check s.nearestPark(at(4000, 4000), 500.0).isNone
    check fileExists(top / "parks" / "data" / "roads" / "10" / $px / ($py & ".txt"))

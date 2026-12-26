import std/[options, os, sequtils, strutils, tables, unittest]
import nimchoo/core/[errors, line]
import nimchoo/pkg/library/geo/position
import nimchoo/pkg/library/vectortile/vectortile
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/resource/download/[fetch, handle, sources]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/reference/names/[countries, landmarks]
import nimchoo/pkg/reference/roads/roads
import nimchoo/pkg/activity/climbs/naming
import nimchoo/pkg/activity/sectors/[match, routes]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[climbrows, env, namesdata, shims, testglobals, tilemake]

proc sectorAt(s: Session, lons: openArray[float], lat: float) =
  ## A sector along a line of latitude, with altitudes that rise.
  var pts: seq[string]
  for i, lon in lons:
    pts.add $lon & " " & $lat & " " & $(100 + i * 10)
  s.db.execute(
    "insert into sector(length_m, route) values (1000, GeomFromText(:wkt, 4326))",
    wkt = "LINESTRING Z(" & pts.join(", ") & ")",
  )
  s.db.climbOfLast(100.0, 5.0)

proc world(name: string): tuple[net: Net, names: Names, roads: Roads, st: Session] =
  let net = Net(chile: @[santiago, sanCristobal, pass, barrio].join("\n") & "\n")
  let top = getTempDir() / "nch-test-climbs-naming" / name
  removeDir(top)
  let st =
    openSession(top / "x.db", allFragments, access = allAccess, extensions = extensions)
  let dl = newDownloads(top / "data", envOf(net), silent())
  (net, newNames(st, dl), newRoads(st, dl), st)

suite "climbs: naming the sectors":
  test "a sector is named from the places near it, once":
    let w = world("once")
    defer:
      w.st.close()
    sectorAt(w.st, [-70.14, -70.135, -70.13, -70.125, -70.12], -32.83)
      # tops out at the pass
    sectorAt(w.st, [-71.0, -71.01], -40.0) # nothing near it
    let r = ensureSectorNames(w.st, w.names, w.roads)
    check r == Named(named: 2)
    check w.st.db.scalar(string, "select name from sector where id = 1") ==
      "Paso Los Libertadores"
    check w.st.db.scalar(string, "select name from sector where id = 2") ==
      "-40.0000,-71.0100" # (nothing near: where it is, its middle)
    check w.st.db.scalar(int, "select count(*) from sector where name is null") == 0
    let gets = w.net.gets.len
    check ensureSectorNames(w.st, w.names, w.roads) == Named() # nothing left to look at
    check w.net.gets.len == gets

  test "one sector can be named alone (`--auto`): the others wait":
    let w = world("only")
    defer:
      w.st.close()
    sectorAt(w.st, [-70.14, -70.135, -70.13, -70.125, -70.12], -32.83)
    sectorAt(w.st, [-71.0, -71.01], -40.0)
    check ensureSectorNames(w.st, w.names, w.roads, only = some(2'i64)) ==
      Named(named: 1)
    check w.st.db.scalar(int, "select count(*) from sector where name is null") == 1
    check w.st.db.scalar(int, "select id from sector where name is null") == 1

  test "without the network the sectors stay unnamed (null) for the next run, said, and the network is asked once":
    let top = getTempDir() / "nch-test-climbs-naming" / "offline"
    removeDir(top)
    let st = openSession(
      top / "x.db", allFragments, access = allAccess, extensions = extensions
    )
    defer:
      st.close()
    var env = envOf(Net())
    var asked: seq[string]
    env.fetcher.get = proc(url: string): FetchResult {.closure, raises: [].} =
      asked.add url
      FetchResult(ok: false, message: "cannot reach download.geonames.org")
    let dl = newDownloads(top / "data", env, silent())
    let (names, roads) = (newNames(st, dl), newRoads(st, dl))
    sectorAt(st, [-70.14, -70.12], -32.83)
    sectorAt(st, [-70.14, -70.12], -32.9)
    let failed = ensureSectorNames(st, names, roads)
    check failed.named == 0 and failed.unreached.len == 2
    check "cannot reach download.geonames.org" in failed.unreached[0]
    check asked.len > 0 and asked.deduplicate == asked
      # (no address asked twice: the second sector is not kept waiting by the same failure)
    check st.db.scalar(int, "select count(*) from sector where name is null") == 2
    # the network back: the same sectors are named now
    let good = Net(chile: @[santiago, sanCristobal, pass, barrio].join("\n") & "\n")
    let gooddl = newDownloads(top / "data", envOf(good), silent())
    let r = ensureSectorNames(st, newNames(st, gooddl), newRoads(st, gooddl))
    check r.named == 2
    check st.db.scalar(int, "select count(*) from sector where name is null") == 0

  test "offline: what is loaded is used, the rest is left (null) and counted, nothing is fetched":
    let w = world("offline-climbs")
    defer:
      w.st.close()
    sectorAt(w.st, [-70.14, -70.135, -70.13, -70.125, -70.12], -32.83)
    var names = w.names
    names.dl.offline = true
    let roads = newRoads(w.st, names.dl)
    let before = ensureSectorNames(w.st, names, roads)
    check before.left == 1 and before.named == 0
    check w.net.gets.len == 0
    check w.st.db.scalar(int, "select count(*) from sector where name is null") == 1
    check ensureSectorNames(w.st, w.names, w.roads).named == 1
      # (a run that may use the network)
    let gets = w.net.gets.len
    sectorAt(w.st, [-70.14, -70.135, -70.13, -70.125, -70.12], -32.831)
    let again = ensureSectorNames(w.st, names, roads) # (the places are loaded now)
    check again.left == 0 and again.named == 1
    check w.net.gets.len == gets

  test "a sector whose route cannot be read is not named, not marked as having no name near, and is said":
    # (the class: a failure is never stored as a result)
    let w = world("damaged")
    defer:
      w.st.close()
    w.st.db.execute("insert into sector(length_m) values (1000)")
    w.st.db.climbOfLast(100.0, 5.0) # (no route)
    sectorAt(w.st, [-70.14, -70.135, -70.13, -70.125, -70.12], -32.83)
    let r = ensureSectorNames(w.st, w.names, w.roads)
    check r.damaged == @[1'i64] and r.named == 1
    check w.st.db.scalar(int, "select name is null from sector where id = 1") == 1
      # (still to do: not "")
    check w.st.db.scalar(string, "select name from sector where id = 2") ==
      "Paso Los Libertadores"
    # said again while it is still damaged, and named once the route is there
    check ensureSectorNames(w.st, w.names, w.roads).damaged == @[1'i64]
    w.st.db.execute(
      "update sector set route = GeomFromText(:wkt, 4326) where id = 1",
      wkt = "LINESTRING Z(-70.14 -32.83 100, -70.12 -32.83 120)",
    )
    let again = ensureSectorNames(w.st, w.names, w.roads)
    check again.damaged.len == 0 and again.named == 1
    check w.st.db.scalar(int, "select count(*) from sector where name is null") == 0

  test "a route is read in one place: none when damaged, or the error that says what to do":
    let w = world("routes")
    defer:
      w.st.close()
    w.st.db.execute("insert into sector(length_m) values (1000)")
    w.st.db.climbOfLast(100.0, 5.0) # (no route)
    check tryRoute(w.st, 1).isNone
    proc said(): string =
      try:
        discard readRoute(w.st, 1)
      except StoreError as e:
        result = e.msg

    const cure =
      " has a route that cannot be read (damaged data): run `nch db --delete` and import again"
    check said() == "a climb or segment not yet named" & cure
    w.st.db.execute("update sector set name = 'Cuesta' where id = 1")
    check said() == "Cuesta" & cure # (its name, never its id)
    sectorAt(w.st, [-70.14, -70.135, -70.13], -32.83)
    check readRoute(w.st, 2).len == 3

  test "a sector added later is named on the next pass":
    let w = world("later")
    defer:
      w.st.close()
    sectorAt(w.st, [-70.14, -70.12], -32.83)
    check ensureSectorNames(w.st, w.names, w.roads).named == 1
    sectorAt(w.st, [-70.54, -70.52], -33.35)
    let r = ensureSectorNames(w.st, w.names, w.roads)
    check r.named == 1
    check w.st.db.scalar(string, "select name from sector where id = 2") ==
      "Lo Barnechea" # (it ends there)

  test "with no cache directory the climbs wait unnamed, and a warning says why":
    let w = world("nocache")
    defer:
      w.st.close()
    sectorAt(w.st, [-70.14, -70.135, -70.13, -70.125, -70.12], -32.83)
    var said: seq[Line]
    let say = proc(l: Line) {.closure, raises: [].} =
      said.add l
    withoutCache:
      check nameClimbs(testGlobals(w.st.path), w.st.store, "climbs", say) ==
        Named(left: 1)
    check said.len == 1 and "no cache directory" in said[0].plainText
    check w.st.db.scalar(int, "select count(*) from sector where name is null") == 1

  test "a landmark of your own holding the top comes before the pass, and works offline":
    let w = world("landmark")
    defer:
      w.st.close()
    addLandmark(w.st, @[], "Mi paso", -70.12, -32.83, 1000.0)
    var names = w.names
    names.dl.offline = true
    sectorAt(w.st, [-70.14, -70.135, -70.13, -70.125, -70.12], -32.83)
    check ensureSectorNames(w.st, names, newRoads(w.st, names.dl)).named == 1
    check w.st.db.scalar(string, "select name from sector where id = 1") == "Mi paso"
    check w.net.gets.len == 0
    # a climb that tops out outside the circle is named as before
    sectorAt(w.st, [-70.54, -70.53, -70.52], -33.35)
    discard ensureSectorNames(w.st, w.names, w.roads)
    check w.st.db.scalar(string, "select name from sector where id = 2") ==
      "Lo Barnechea"

suite "climbs: named when no place is near":
  # a tile of the map far from the places of the names (-71.0, -36.0), the climb across its middle, west to east
  let (tx, ty) = tileOf(14, -71.0, -36.0)
  proc at(x, y: int): (float, float) =
    ## A point of the tile, in the units of its extent.
    let p = lonLat(14, tx, ty, 4096, (int32(x), int32(y)))
    (p.lon, p.lat)

  proc climbAcross(st: Session) =
    var lons: seq[float]
    for x in countup(500, 3500, 500):
      lons.add at(x, 2048)[0]
    sectorAt(st, lons, at(0, 2048)[1])

  proc parks(net: Net, name: string, corners: seq[(int, int)]) =
    ## A park in the tile of parks (zoom 10) that holds the map's tile, its corners given in the units of the map's.
    var ring: seq[(int, int)]
    for (x, y) in corners:
      ring.add (((tx mod 16) * 4096 + x) div 16, ((ty mod 16) * 4096 + y) div 16)
    net.bodies[urlFor(mapTile, mapBuild & "/10/" & $(tx div 16) & "/" & $(ty div 16))] = tileBytes(
      @[
        layerBytes(
          "park",
          @["name", "class"],
          @[textValue(name), textValue("nature_reserve")],
          @[TileFeature(kind: 3, tags: @[0, 0, 1, 1], geometry: ring(ring))],
        )
      ]
    )

  test "by the road along it":
    let w = world("road")
    defer:
      w.st.close()
    w.net.bodies[urlFor(mapTile, mapBuild & "/14/" & $tx & "/" & $ty)] = tileBytes(
      @[
        layerBytes(
          "transportation_name",
          @["name", "class"],
          @[textValue("Camino Al Alfalfal"), textValue("tertiary")],
          @[
            TileFeature(
              kind: 2, tags: @[0, 0, 1, 1], geometry: line(@[(0, 2048), (4096, 2048)])
            )
          ],
        )
      ]
    )
    parks(w.net, "Reserva Lejana", @[(0, 0), (100, 0), (100, 100), (0, 100)])
      # (the road comes first)
    climbAcross(w.st)
    check ensureSectorNames(w.st, w.names, w.roads) == Named(named: 1)
    check w.st.db.scalar(string, "select name from sector") == "Camino Al Alfalfal"

  test "by a road named after a pass, before the places at its top; by another road, after them":
    for (road, name) in [
      ("Cuesta Barriga", "Cuesta Barriga"), ("Ruta 68", "Morro del Fraile")
    ]:
      let w = world("pass-road")
      defer:
        w.st.close()
      w.net.bodies[urlFor(mapTile, mapBuild & "/14/" & $tx & "/" & $ty)] = tileBytes(
        @[
          layerBytes(
            "transportation_name",
            @["name", "class"],
            @[textValue(road), textValue("primary")],
            @[
              TileFeature(
                kind: 2, tags: @[0, 0, 1, 1], geometry: line(@[(0, 2048), (4096, 2048)])
              )
            ],
          )
        ]
      )
      let top = at(3500, 2048)
      w.net.chile &= gn(7, "Morro del Fraile", top[1], top[0], "T", "MT") & "\n"
      climbAcross(w.st)
      discard ensureSectorNames(w.st, w.names, w.roads)
      check w.st.db.scalar(string, "select name from sector") == name

  test "not by a road along less than half of it":
    let w = world("short-road")
    defer:
      w.st.close()
    w.net.bodies[urlFor(mapTile, mapBuild & "/14/" & $tx & "/" & $ty)] = tileBytes(
      @[
        layerBytes(
          "transportation_name",
          @["name", "class"],
          @[textValue("Ruta 68"), textValue("motorway")],
          @[
            TileFeature(
              kind: 2, tags: @[0, 0, 1, 1], geometry: line(@[(0, 2048), (1500, 2048)])
            )
          ],
        )
      ]
    ) # (along a third of it)
    climbAcross(w.st)
    discard ensureSectorNames(w.st, w.names, w.roads)
    check w.st.db.scalar(string, "select name from sector") ==
      positionText((at(2000, 2048)[0], at(2000, 2048)[1])) # (nothing else: where it is)

  test "by the park it is in, or near":
    let w = world("in-park")
    defer:
      w.st.close()
    parks(w.net, "Santuario Los Nogales", @[(0, 0), (4096, 0), (4096, 4096), (0, 4096)])
    climbAcross(w.st)
    discard ensureSectorNames(w.st, w.names, w.roads)
    check w.st.db.scalar(string, "select name from sector") == "Santuario Los Nogales"
    let v = world("near-park")
    defer:
      v.st.close()
    parks(v.net, "Quebrada de La Plata", @[(0, 0), (500, 0), (500, 500), (0, 500)])
    climbAcross(v.st)
    discard ensureSectorNames(v.st, v.names, v.roads)
    check v.st.db.scalar(string, "select name from sector") ==
      "near Quebrada de La Plata"

  test "by a pass, peak or hill within 5 km (a pass first), before a park it is only near":
    let w = world("hill")
    defer:
      w.st.close()
    w.net.chile &=
      gn(7, "Cuesta de Lo Prado", -36.03, -71.0, "T", "PASS") & "\n" & # (3 km)
      gn(8, "Cerro San Francisco", -36.02, -71.0, "T", "HLL") & "\n" # (2 km, but a hill)
    parks(w.net, "Quebrada de La Plata", @[(0, 0), (500, 0), (500, 500), (0, 500)])
    climbAcross(w.st)
    discard ensureSectorNames(w.st, w.names, w.roads)
    check w.st.db.scalar(string, "select name from sector") == "near Cuesta de Lo Prado"
    let v = world("hill-in-park")
    defer:
      v.st.close()
    v.net.chile &= gn(7, "Cuesta de Lo Prado", -36.03, -71.0, "T", "PASS") & "\n"
    parks(v.net, "Santuario Los Nogales", @[(0, 0), (4096, 0), (4096, 4096), (0, 4096)])
    climbAcross(v.st)
    discard ensureSectorNames(v.st, v.names, v.roads)
    check v.st.db.scalar(string, "select name from sector") == "Santuario Los Nogales"
      # (the park it is in comes first)

  test "by the town it is near, within 50 km":
    let w = world("town")
    defer:
      w.st.close()
    w.net.chile &=
      gn(5, "Curacaví", -36.2, -71.0, "P", "PPL", 1000) & "\n" & # (22 km)
      gn(6, "Pueblo Viejo", -36.1, -71.0, "P", "PPLQ") & "\n" # (abandoned: not a town)
    climbAcross(w.st)
    discard ensureSectorNames(w.st, w.names, w.roads)
    check w.st.db.scalar(string, "select name from sector") == "near Curacaví"

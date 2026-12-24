import std/[math, options, strutils, tables, unittest]
import nimchoo/core/errors
import nimchoo/pkg/library/vectortile/vectortile
import nimchoo/pkg/resource/db/store
import nimchoo/pkg/resource/download/[fetch, handle, sources]
import nimchoo/pkg/reference/names/[activity, countries, landmarks, lookup, shape]
import nimchoo/pkg/reference/roads/roads
import ../../support/[namesdata, shims, tilemake]

func f(name, code: string, isPlace = false): Found =
  Found(name: name, code: code, isPlace: isPlace)

proc path(
    points: openArray[(float, float)], step = 0.0005
): tuple[lons, lats: seq[float]] =
  ## A route through the points (lon, lat), a position about every 50 m.
  for k in 0 ..< points.high:
    let (x0, y0) = points[k]
    let (x1, y1) = points[k + 1]
    let n = max(1, int(max(abs(x1 - x0), abs(y1 - y0)) / step))
    for i in 0 ..< n:
      result.lons.add x0 + (x1 - x0) * i.float / n.float
      result.lats.add y0 + (y1 - y0) * i.float / n.float
  result.lons.add points[^1][0]
  result.lats.add points[^1][1]

proc world(name: string): tuple[names: Names, roads: Roads, st: Store, net: Net] =
  let net = Net(chile: @[santiago, sanCristobal, pass, lake, barrio].join("\n") & "\n")
  let (st, dir) = fresh(name)
  let dl = newDownloads(dir, envOf(net), silent())
  (newNames(st, dl), newRoads(st, dl), st, net)

# Santiago (-70.65, -33.46) to Lo Barnechea (-70.52, -33.35), about 18 km
const home = (-70.65, -33.46)
const barnechea = (-70.52, -33.35)

suite "names: an activity's time zone, from the places near its start":
  func z(zone: string): Found =
    Found(name: "x", code: "PPL", zone: some(zone))

  test "the zone most of the nearest give; the nearest's of two as common; none if none gives one":
    check zoneOf([(z("America/Santiago"), 10.0)]) == some("America/Santiago")
    check zoneOf(
      [
        (z("Africa/Douala"), 1.0),
        (z("America/Santiago"), 5.0),
        (z("America/Santiago"), 9.0),
      ]
    ) == some("America/Santiago") # (a place GeoNames gives the wrong zone is outvoted)
    check zoneOf([(z("America/Mendoza"), 3.0), (z("America/Santiago"), 2.0)]) ==
      some("America/Santiago")
    check zoneOf([(Found(name: "x", code: "PPL"), 1.0)]).isNone and zoneOf([]).isNone
    var far: seq[(Found, float)]
    for k in 0 ..< 15:
      far.add (z("America/Santiago"), float(k))
    for k in 0 ..< 20:
      far.add (z("America/Mendoza"), 100.0 + float(k))
    check zoneOf(far) == some("America/Santiago") # (only the nearest 15 vote)

suite "names: an activity's name, the pieces":
  test "the kinds of destination":
    check destKind(f("Santiago", "PPLC", true)) == some(dkTown)
    check destKind(f("Lo Barnechea", "PPLX", true)) == some(dkSection)
    check destKind(f("Parque", "PRK")) == some(dkPark) and
      destKind(f("Reserva", "RESN")) == some(dkPark)
    check destKind(f("Laguna", "LK")) == some(dkLake)
    check destKind(f("Cajón del Maipo", "VAL")) == some(dkArea)
    check destKind(f("El Toyo", "FRM")) == some(dkFarm)
    check destKind(f("Viejo", "PPLQ", true)).isNone and
      destKind(f("Paso", "PASS")).isNone and destKind(f("Ruta", "RD")).isNone
  test "the first kind wins, however far; the closest within a kind":
    let found = @[
      (f("Cerca", "FRM"), 100.0),
      (f("Barrio", "PPLX", true), 600.0),
      (f("Lejos", "PPL", true), 9000.0),
      (f("Otro", "PPL", true), 8000.0),
    ]
    check choose(found).get.name == "Otro"
      # a town beats a nearer section and a nearer farm
    check choose(found[0 .. 1]).get.name == "Barrio"
    check choose(found[0 .. 0]).get.name == "Cerca"
    check choose(@[(f("Paso", "PASS"), 5.0)]).isNone
    check choose(newSeq[(Found, float)]()).isNone
  test "the start place: plain within 5 km, near within 20 km, none beyond; only populated places":
    check startText(
      @[(f("Santiago", "PPLC", true), 3000.0), (f("Cerro", "HLL"), 100.0)]
    ) == "Santiago"
    check startText(@[(f("Santiago", "PPLC", true), 5000.0)]) == "Santiago"
    check startText(@[(f("Santiago", "PPLC", true), 5001.0)]) == "near Santiago"
    check startText(@[(f("Santiago", "PPLC", true), 20001.0)]) == ""
    check startText(
      @[(f("Viejo", "PPLQ", true), 10.0), (f("Santiago", "PPL", true), 4000.0)]
    ) == "Santiago"
    check startText(newSeq[(Found, float)]()) == ""
    check startText(
      @[(f("Lejos", "PPL", true), 9000.0), (f("Cerca", "PPLX", true), 900.0)]
    ) == "Cerca"
  test "the forms":
    check nameFor(skOutAndBack, "S", "El Toyo", "V") == "El Toyo and back"
    check nameFor(skOneWay, "S", "Lo Barnechea", "V") == "to Lo Barnechea"
    check nameFor(skLoop, "S", "D", "El Peñón") == "loop via El Peñón"
    check nameFor(skMixed, "S", "D", "Recoleta") == "around Recoleta"
    check nameFor(skLocal, "Santiago", "", "") == "at Santiago"
    check nameFor(skLocal, "near Santiago", "", "") == "near Santiago"
    check nameFor(skLocal, "", "", "") == ""
    check nameFor(skOutAndBack, "S", "", "V") == "" and
      nameFor(skLoop, "S", "D", "") == ""

suite "names: an activity's name, from a route":
  test "out and back to a place: '<destination> and back', and the start":
    let w = world("outback")
    defer:
      w.st.close()
    let r = path([home, barnechea, home])
    let got = nameActivity(w.names, w.roads, [(r.lons, r.lats)])
    check got.shape == skOutAndBack
    check got.name == "Lo Barnechea and back" and got.start == "Santiago"
  test "one way: 'to <destination>'":
    let w = world("oneway")
    defer:
      w.st.close()
    let r = path([home, barnechea])
    let got = nameActivity(w.names, w.roads, [(r.lons, r.lats)])
    check got.shape == skOneWay and got.name == "to Lo Barnechea" and
      got.start == "Santiago"
  test "a loop: 'loop via <feature>', a feature well away from the start along the route":
    let w = world("loop")
    defer:
      w.st.close()
    # east, north to Lo Barnechea's latitude, west along it (past Lo Barnechea), and south home
    let r = path([home, (-70.40, -33.46), (-70.40, -33.35), (-70.65, -33.35), home])
    let got = nameActivity(w.names, w.roads, [(r.lons, r.lats)])
    check got.shape == skLoop
    check got.name == "loop via Lo Barnechea"
  test "a stretch with a bad fix is left out, and costs no download; the others are still searched":
    let r = path([home, (-70.40, -33.46), (-70.40, -33.35), (-70.65, -33.35), home])
    let clean = world("loop clean")
    defer:
      clean.st.close()
    discard nameActivity(clean.names, clean.roads, [(r.lons, r.lats)])
    let w = world("loop bad fix")
    defer:
      w.st.close()
    # (a fix at the other side of the world, between two real ones)
    let bad: Part = (@[-70.45, 110.0, -70.46], @[-33.40, 10.0, -33.41])
    let got = nameActivity(w.names, w.roads, [(r.lons, r.lats), bad])
    check got.gpsErrors == 1
    check w.net.gets.len == clean.net.gets.len
  test "a short ride is 'at <start>'":
    let w = world("local")
    defer:
      w.st.close()
    let r = path([home, (-70.65, -33.455), (-70.645, -33.455), home])
    let got = nameActivity(w.names, w.roads, [(r.lons, r.lats)])
    check got.shape == skLocal and got.name == "at Santiago" and got.start == "Santiago"
  proc roadAt(net: Net, place: (float, float), name: string) =
    ## A road across the tile of the map that holds the place, through it.
    let (x, y) = tileOf(14, place[0], place[1])
    let north = lonLat(14, x, y, 4096, (0'i32, 0'i32)).lat
    let south = lonLat(14, x, y, 4096, (0'i32, 4096'i32)).lat
    let at = int((north - place[1]) / (north - south) * 4096)
    net.bodies[urlFor(mapTile, mapBuild & "/14/" & $x & "/" & $y)] = tileBytes(
      @[
        layerBytes(
          "transportation_name",
          @["name", "class"],
          @[textValue(name), textValue("primary")],
          @[
            TileFeature(
              kind: 2, tags: @[0, 0, 1, 1], geometry: line(@[(0, at), (4096, at)])
            )
          ],
        )
      ]
    )

  test "a ride that turned round on a road named after a pass went to the pass, whatever else is there":
    let w = world("passroad")
    defer:
      w.st.close()
    w.net.chile &=
      gn(7, "Cerro Cerca", barnechea[1] + 0.001, barnechea[0], "T", "MT") & "\n"
    w.net.roadAt(barnechea, "Cuesta Barriga")
    let r = path([home, barnechea, home])
    check nameActivity(w.names, w.roads, [(r.lons, r.lats)]).name ==
      "Cuesta Barriga and back"
    let v = world("street")
    defer:
      v.st.close()
    v.net.roadAt(barnechea, "Avenida Puerto Montt")
    check nameActivity(v.names, v.roads, [(r.lons, r.lats)]).name ==
      "Lo Barnechea and back"

  test "a pass, then a peak, then a hill within 700 m of the turning point comes before a town; not one further off":
    let r = path([home, barnechea, home])
    proc named(name: string, places: seq[string]): string =
      let w = world(name)
      defer:
        w.st.close()
      w.net.chile &= places.join("\n") & "\n"
      nameActivity(w.names, w.roads, [(r.lons, r.lats)]).name

    let (x, y) = barnechea
    let hill = gn(7, "Morro La Cabra", y + 0.001, x, "T", "HLL")
    let cuesta = gn(8, "Cuesta Zapata", y + 0.005, x, "T", "CUET") # (560 m)
    let far = gn(9, "Cerro Lejos", y + 0.008, x, "T", "MT") # (890 m)
    check named("hill", @[hill, far]) == "Morro La Cabra and back"
    check named("cuesta", @[hill, cuesta]) == "Cuesta Zapata and back"
    check named("far", @[far]) == "Lo Barnechea and back"

  test "a landmark at the turning point comes first":
    let w = world("landmark")
    defer:
      w.st.close()
    addLandmark(w.st, @[], "Mi destino", barnechea[0], barnechea[1], 1500.0)
    let r = path([home, barnechea, home])
    let got = nameActivity(w.names, w.roads, [(r.lons, r.lats)])
    check got.name == "Mi destino and back" and got.start == "Santiago"
  test "a landmark along a loop is 'loop via <landmark>'":
    let w = world("loop landmark")
    defer:
      w.st.close()
    addLandmark(w.st, @[], "Mi cuesta", -70.40, -33.40, 1000.0)
    let r = path([home, (-70.40, -33.46), (-70.40, -33.35), (-70.65, -33.35), home])
    check nameActivity(w.names, w.roads, [(r.lons, r.lats)]).name == "loop via Mi cuesta"
  test "offline with nothing loaded: an OfflineError, nothing is fetched, nothing half-named":
    let w = world("offline")
    defer:
      w.st.close()
    var names = w.names
    names.dl.offline = true
    let r = path([home, barnechea, home])
    expect OfflineError:
      discard nameActivity(names, newRoads(names.st, names.dl), [(r.lons, r.lats)])
    check w.net.gets.len == 0
  test "no positions: nothing":
    let w = world("none")
    defer:
      w.st.close()
    check nameActivity(w.names, w.roads, newSeq[Part]()) == ActivityNames()
  test "no network: an error that says why":
    let (st, dir) = fresh("nonet")
    defer:
      st.close()
    var env = envOf(Net())
    env.fetcher.get = proc(url: string): FetchResult {.closure, raises: [].} =
      FetchResult(ok: false, message: "cannot reach download.geonames.org")
    let names = newNames(st, newDownloads(dir, env, silent()))
    let r = path([home, barnechea, home])
    expect DownloadError:
      discard nameActivity(names, newRoads(names.st, names.dl), [(r.lons, r.lats)])

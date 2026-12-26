## The way into the roads: `openRoads(g, st)` opens the downloads (`download/handle`: the cache, `--no-network`, the
## downloads told in the log and on the screen); `ensureRoads` puts the roads of a box in the database (from the cache,
## or fetched: `source.nim`), `ensureRoutes` the cycle routes (`routesource.nim`) and `ensureParks` the parks, each kept
## in the cache in the same form; `roadsAlong`, `routesAlong` and `roadMeeting` say what lies along a line and what
## meets it, `roadsNear` what is at a point, and `nearestPark` what park is near a point.
##
## Lengths and distances are in metres, in the UTM zone of the line (`db/sqltext.utmSrid`).  A road cut at the edge of a
## tile is in both tiles (the tiles overlap a little): what lies along a line is measured on the union of a name's
## lines, so that nothing is counted twice.

import std/[json, options, os, sequtils, strformat, strutils]
import ../../../core/[errors, globals, line]
import ../../library/atomic/atomic
import ../../library/geo/[box, geo]
import ../../library/vectortile/vectortile
import ../../resource/db/[sqltext, statement, store]
import ../../resource/download/[fetch, handle, sources]
import ./[routesource, source, tilefile]

{.push raises: [].}

type
  Roads* = object
    st: Store
    dl: Downloads
    tiles: MapTiles

  LonLat* = tuple[lon, lat: float]

func newRoads*(st: Store, dl: Downloads): Roads =
  ## The roads for `st`, fetched through `dl`.
  Roads(st: st, dl: dl, tiles: mapTilesOf(dl))

proc openRoads*(
    g: Globals,
    st: Store,
    command: string,
    say: proc(line: Line) {.closure, raises: [].},
): Option[Roads] =
  ## The roads for `st`, as `command` (the name the log uses).  None if there is no cache directory to keep them in.
  ## `say` is where the downloads are told on the screen (a line each).
  let dl = openDownloads(g, command, say)
  if dl.isNone:
    return none(Roads)
  some(newRoads(st, dl.get))

func lineText(points: openArray[LonLat]): string =
  ## "LINESTRING(lon lat, ...)".
  var parts: seq[string]
  for p in points:
    parts.add formatFloat(p.lon, ffDecimal, 7) & " " & formatFloat(p.lat, ffDecimal, 7)
  "LINESTRING(" & parts.join(", ") & ")"

type Ways = enum
  ## the kinds of named thing kept: the map's roads, the cycle routes, and the map's parks (their outlines)
  wsRoads
  wsRoutes
  wsParks

func zoomOf(w: Ways): int =
  case w
  of wsRoads: roadZoom
  of wsRoutes: routeZoom
  of wsParks: parkZoom

func sourceOf(w: Ways): Source =
  ## (the source whose directory in the cache the ways are kept in)
  case w
  of wsRoads, wsParks: mapTile
  of wsRoutes: routeTile

func tablesOf(w: Ways): tuple[tiles, ways, kind: string] =
  ## the table of the tiles read, the table of the ways, and the ways' column of their kind
  case w
  of wsRoads:
    ("road_tile", "road", "class")
  of wsRoutes:
    ("route_tile", "cycle_route", "network")
  of wsParks:
    ("park_tile", "park", "class")

func tileName(w: Ways, x, y: int): string =
  fmt"{zoomOf(w)}/{x}/{y}"

func keptOf(w: Ways): string =
  ## what a tile's file keeps
  case w
  of wsRoads: roadsKept
  of wsRoutes: routesKept
  of wsParks: parksKept

proc keptPath(r: Roads, w: Ways, x, y: int): string =
  ## Where the ways of a tile are kept in the cache.
  sourceDir(r.dl.dataDir, sourceOf(w)) / $zoomOf(w) / $x / ($y & ".txt")

proc kept(r: Roads, w: Ways, x, y: int): Option[seq[Road]] =
  ## The ways of a tile kept in the cache; none if they are not there, or the file is damaged.
  let path = r.keptPath(w, x, y)
  try:
    if fileExists(path):
      return parseRoads(readFile(path), keptOf(w))
  except IOError, OSError:
    discard

proc keep(r: Roads, w: Ways, x, y: int, roads: seq[Road]) =
  ## Keep the ways of a tile in the cache; if that cannot be done they are used all the same, and the log says why.
  let path = r.keptPath(w, x, y)
  try:
    createDir(path.parentDir)
    writeAtomic(path, roadsText(roads, keptOf(w)))
  except IOError, OSError:
    r.dl.sink(
      DownloadEvent(
        kind: deFailed,
        source: sourceOf(w).name,
        url: path,
        why:
          "cannot keep the ways of tile " & tileName(w, x, y) & ": " &
          getCurrentExceptionMsg(),
      )
    )

proc fetched(r: Roads, w: Ways, x, y: int): seq[Road] {.raises: [DownloadError].} =
  case w
  of wsRoads:
    r.tiles.roadsOf(x, y)
  of wsRoutes:
    r.dl.routesOf(x, y)
  of wsParks:
    r.tiles.parksOf(x, y)

proc loadTile(r: Roads, w: Ways, x, y: int) {.raises: [StoreError, DownloadError].} =
  ## The ways of a tile, into the database (from the cache, or fetched and kept).
  let name = tileName(w, x, y)
  let t = tablesOf(w)
  if r.st.db.scalar(
    int, "select count(*) from " & t.tiles & " where tile = :name", name = name
  ) > 0:
    return
  var roads = r.kept(w, x, y)
  if roads.isNone:
    roads = some(r.fetched(w, x, y))
    r.keep(w, x, y, roads.get)
  r.st.writing:
    r.st.db.execute(
      "insert or ignore into " & t.tiles & "(tile) values (:name)", name = name
    )
    if r.st.db.scalar(int, "select changes()") == 0:
      return # (another process has put it there meanwhile)
    for road in roads.get:
      r.st.db.execute(
        "insert into " & t.ways & "(tile, name, " & t.kind &
          ", line) values (:name, :road, :kind, GeomFromText(:line, 4326))",
        name = name,
        road = road.name,
        kind = road.class,
        line = lineText(road.points),
      )

proc ensure(r: Roads, w: Ways, b: Box) {.raises: [StoreError, DownloadError].} =
  let (west, north) = tileOf(zoomOf(w), b.minX, b.maxY)
  let (east, south) = tileOf(zoomOf(w), b.maxX, b.minY)
  for x in west .. east:
    for y in north .. south:
      r.loadTile(w, x, y)

proc ensureRoads*(r: Roads, b: Box) {.raises: [StoreError, DownloadError].} =
  ## The roads of every tile the box meets are in the database.  A DownloadError (and the reason told to the sink) if a
  ## tile cannot be had.
  r.ensure(wsRoads, b)

proc ensureRoutes*(r: Roads, b: Box) {.raises: [StoreError, DownloadError].} =
  ## The cycle routes of every tile the box meets are in the database, as `ensureRoads`.
  r.ensure(wsRoutes, b)

proc ensureParks*(r: Roads, b: Box) {.raises: [StoreError, DownloadError].} =
  ## The parks of every tile the box meets are in the database, as `ensureRoads`.
  r.ensure(wsParks, b)

proc boxOf(line: openArray[LonLat], marginM: float): Box =
  var lons, lats: seq[float]
  for p in line:
    lons.add p.lon
    lats.add p.lat
  widened(lons, lats, marginM)

const pieceM = 500.0
  ## a line is searched for what lies along it a piece this long at a time (`piecesOf`)

func piecesOf(line: openArray[LonLat], marginM: float): string =
  ## The boxes round the pieces of the line, each `pieceM` long or a step more (the last point of one the first of the
  ## next), widened by `marginM`: the JSON list `inBoxes` asks for.  (A line from end to end of a city, across it, has
  ## in its one box the roads of half the city; in its pieces' boxes, those beside it.)
  var boxes: seq[string]
  var (start, run) = (0, 0.0)
  for i in 1 .. line.high:
    run += haversine(line[i - 1].lon, line[i - 1].lat, line[i].lon, line[i].lat)
    if run >= pieceM or i == line.high:
      let b = boxOf(line[start .. i], marginM)
      boxes.add "[" & $b.minX & "," & $b.minY & "," & $b.maxX & "," & $b.maxY & "]"
      (start, run) = (i, 0.0)
  "[" & boxes.join(",") & "]"

const
  classes = ["trunk", "primary", "secondary", "tertiary", "minor"]
    ## the classes of road by importance, the most first; the others (service roads, tracks, bus lanes, cycleways) after
  classRank =
    "case r.class " & (
      block:
        var whens = ""
        for i, c in classes:
          whens.add "when '" & c & "' then " & $i & " "
        whens
    ) & "else " & $classes.len & " end"

  inMetres =
    "(select ST_Transform(g, srid) m, ST_Transform(n, srid) nm, srid from (select g, n, " &
    utmSrid("g") &
    " srid from (select GeomFromText(:line, 4326) g, MakePoint(:lon, :lat, 4326) n)))"
    ## the line asked about (`m`) and a point (`nm`), in metres, with their zone (`srid`)

  nearLine =
    "with q as materialized (select l.*, ST_Buffer(l.m, :radius) near from " & inMetres &
    " l) "
    ## the line asked about, made once (`inMetres`), and what is within `:radius` of it (`near`): of what the pieces'
    ## boxes hold, only what comes that near is buffered and joined

  alongSql =
    nearLine &
    "select r.name, ST_Length(ST_Intersection(q.m, ST_Union(ST_Buffer(ST_Transform(r.line, q.srid), :radius)))) metres " &
    "from road r, q where " & inBoxes("r.id", "road", "line", ":boxes") &
    " and ST_Intersects(q.near, ST_Transform(r.line, q.srid))" &
    " group by r.name having metres > 0 order by metres desc, r.name"

  networks = ["LOC", "REG", "NAT", "INT"]
    ## the networks of cycle routes, the most local first: the name a rider uses (Mapocho 42k, not EuroVelo 3)
  networkRank =
    "case r.network " & (
      block:
        var whens = ""
        for i, n in networks:
          whens.add "when '" & n & "' then " & $i & " "
        whens
    ) & "else " & $networks.len & " end"

  routesAlongSql =
    nearLine & "select r.name, " & networkRank &
    " rank, ST_Length(ST_Intersection(q.m, ST_Union(ST_Buffer(ST_Transform(r.line, q.srid), :radius)))) / ST_Length(q.m) share " &
    "from cycle_route r, q where " & inBoxes("r.id", "cycle_route", "line", ":boxes") &
    " and ST_Intersects(q.near, ST_Transform(r.line, q.srid))" &
    " group by r.name having share >= :least order by min(rank), share desc, r.name"

  nearestParkSql =
    "select r.name, min(case when coalesce(ST_Within(MakePoint(:lon, :lat, 4326), MakePolygon(r.line)), 0) then 0 " &
    "else ST_Distance(q.nm, ST_Transform(r.line, q.srid)) end) d " & "from park r, " &
    inMetres & " q where " & inBox("r.id", "park", "line", cornerMarks) &
    " group by r.name having d <= :radius order by d, r.name limit 1"
    ## (a ring cut at the edge of a tile is still closed, so it is a polygon too)

  nearSql =
    "select r.name, min(ST_Distance(q.nm, ST_Transform(r.line, q.srid))) d from road r, " &
    inMetres & " q where " & inBox("r.id", "road", "line", cornerMarks) &
    " group by r.name having d <= :radius order by d, r.name"

  meetingSql =
    "select r.name, " & classRank &
    " rank, min(ST_Distance(q.nm, ST_Transform(r.line, q.srid))) d " & "from road r, " &
    inMetres & " q where " & inBox("r.id", "road", "line", cornerMarks) &
    " and r.class <> 'motorway' and r.name not in (select value from json_each(:but))" &
    " and ST_Distance(q.m, ST_Transform(r.line, q.srid)) <= :touch " &
    "group by r.name having d <= :radius order by min(rank), d, r.name limit 1"

proc roadsAlong*(
    st: Store, line: openArray[LonLat], withinM: float
): seq[tuple[name: string, metres: float]] {.raises: [StoreError].} =
  ## The roads that lie along the line (within `withinM` of it), with how much of the line each covers, the most first.
  ## The roads round it must be in the database (`ensureRoads`).
  if line.len < 2:
    return
  st.db.query(
    tuple[name: string, metres: float],
    alongSql,
    line = lineText(line),
    lon = line[0].lon,
    lat = line[0].lat,
    radius = withinM,
    boxes = piecesOf(line, withinM),
  )

proc routesAlong*(
    st: Store, line: openArray[LonLat], withinM, least: float
): seq[string] {.raises: [StoreError].} =
  ## The cycle routes that lie along at least the share `least` of the line (within `withinM` of it), the most local
  ## first (`networks`), then the most along.  The routes round it must be in the database (`ensureRoutes`).
  if line.len < 2:
    return
  st.db
    .query(
      tuple[name: string, rank: int, share: float],
      routesAlongSql,
      line = lineText(line),
      lon = line[0].lon,
      lat = line[0].lat,
      radius = withinM,
      least = least,
      boxes = piecesOf(line, withinM),
    )
    .mapIt(it.name)

proc nearestPark*(
    st: Store, at: LonLat, withinM: float
): Option[tuple[name: string, metres: float]] {.raises: [StoreError].} =
  ## The park or reserve nearest the point, within `withinM`, and how far it is (0 if the point is in it); none if there
  ## is none so near.  The parks round it must be in the database (`ensureParks`).
  let b = boxOf([at], withinM)
  let found = st.db.query(
    tuple[name: string, metres: float],
    nearestParkSql,
    line = lineText([at, at]),
    lon = at.lon,
    lat = at.lat,
    radius = withinM,
    west = b.minX,
    south = b.minY,
    east = b.maxX,
    north = b.maxY,
  )
  if found.len > 0:
    return some(found[0])

proc roadsNear*(
    st: Store, at: LonLat, withinM: float
): seq[string] {.raises: [StoreError].} =
  ## The roads within `withinM` of the point, the nearest first.  The roads round it must be in the database
  ## (`ensureRoads`).
  let b = boxOf([at], withinM)
  st.db
    .query(
      tuple[name: string, metres: float],
      nearSql,
      line = lineText([at, at]),
      lon = at.lon,
      lat = at.lat,
      radius = withinM,
      west = b.minX,
      south = b.minY,
      east = b.maxX,
      north = b.maxY,
    )
    .mapIt(it.name)

proc roadMeeting*(
    st: Store,
    line: openArray[LonLat],
    near: LonLat,
    withinM, touchM: float,
    but: openArray[string],
): Option[string] {.raises: [StoreError].} =
  ## The road, not one of `but`, that the line meets (comes within `touchM` of: crossing it, or turning off or onto it)
  ## within `withinM` of the point: the most important (by its class), then the nearest; none if none does.  Not a
  ## motorway: it passes over or under a junction, not through it.  The roads round it must be in the database
  ## (`ensureRoads`).
  if line.len < 2:
    return
  let b = boxOf(line, touchM)
  let found = st.db.query(
    tuple[name: string, rank: int, d: float],
    meetingSql,
    line = lineText(line),
    lon = near.lon,
    lat = near.lat,
    radius = withinM,
    touch = touchM,
    but = $(%(@but)),
    west = b.minX,
    south = b.minY,
    east = b.maxX,
    north = b.maxY,
  )
  if found.len > 0:
    return some(found[0].name)

## The way into the roads: `openRoads(g, st)` opens the downloads (`download/handle`: the cache, `--no-network`, the
## downloads told in the log and on the screen); `ensureRoads` puts the roads of a box in the database (from the cache,
## or fetched: `source.nim`); `roadsAlong` and `roadCrossing` say what lies along a line and what crosses it.
##
## Lengths and distances are in metres, in the UTM zone of the line (`db/sqltext.utmSrid`).  A road cut at the edge of a
## tile is in both tiles (the tiles overlap a little): what lies along a line is measured on the union of a name's
## lines, so that nothing is counted twice.

import std/[json, options, os, strformat, strutils]
import ../../../core/[errors, globals, line]
import ../../library/atomic/atomic
import ../../library/geo/box
import ../../library/vectortile/vectortile
import ../../resource/db/[sqltext, statement, store]
import ../../resource/download/[fetch, handle, sources]
import ./[source, tilefile]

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

func tileName(x, y: int): string =
  fmt"{roadZoom}/{x}/{y}"

proc keptPath(r: Roads, x, y: int): string =
  ## Where the roads of a tile are kept in the cache.
  sourceDir(r.dl.dataDir, mapTile) / $roadZoom / $x / ($y & ".txt")

proc kept(r: Roads, x, y: int): Option[seq[Road]] =
  ## The roads of a tile kept in the cache; none if they are not there, or the file is damaged.
  let path = r.keptPath(x, y)
  try:
    if fileExists(path):
      return parseRoads(readFile(path))
  except IOError, OSError:
    discard

proc keep(r: Roads, x, y: int, roads: seq[Road]) =
  ## Keep the roads of a tile in the cache; if that cannot be done they are used all the same, and the log says why.
  let path = r.keptPath(x, y)
  try:
    createDir(path.parentDir)
    writeAtomic(path, roadsText(roads))
  except IOError, OSError:
    r.dl.sink(
      DownloadEvent(
        kind: deFailed,
        source: mapTile.name,
        url: path,
        why:
          "cannot keep the roads of tile " & tileName(x, y) & ": " &
          getCurrentExceptionMsg(),
      )
    )

proc loadTile(r: Roads, x, y: int) {.raises: [StoreError, DownloadError].} =
  ## The roads of a tile, into the database (from the cache, or fetched and kept).
  let name = tileName(x, y)
  if r.st.db.scalar(
    int, "select count(*) from road_tile where tile = :name", name = name
  ) > 0:
    return
  var roads = r.kept(x, y)
  if roads.isNone:
    roads = some(r.tiles.roadsOf(x, y))
    r.keep(x, y, roads.get)
  r.st.writing:
    r.st.db.execute("insert or ignore into road_tile(tile) values (:name)", name = name)
    for road in roads.get:
      r.st.db.execute(
        "insert into road(tile, name, class, line) values (:name, :road, :class, GeomFromText(:line, 4326))",
        name = name,
        road = road.name,
        class = road.class,
        line = lineText(road.points),
      )

proc ensureRoads*(r: Roads, b: Box) {.raises: [StoreError, DownloadError].} =
  ## The roads of every tile the box meets are in the database.  A DownloadError (and the reason told to the sink) if a
  ## tile cannot be had.
  let (west, north) = tileOf(roadZoom, b.minX, b.maxY)
  let (east, south) = tileOf(roadZoom, b.maxX, b.minY)
  for x in west .. east:
    for y in north .. south:
      r.loadTile(x, y)

proc boxOf(line: openArray[LonLat], marginM: float): Box =
  var lons, lats: seq[float]
  for p in line:
    lons.add p.lon
    lats.add p.lat
  widened(lons, lats, marginM)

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

  alongSql =
    "select r.name, ST_Length(ST_Intersection(q.m, ST_Union(ST_Buffer(ST_Transform(r.line, q.srid), :radius)))) metres " &
    "from road r, " & inMetres & " q where " & inBox(
      "r.id", "road", "line", cornerMarks
    ) & " group by r.name having metres > 0 order by metres desc, r.name"

  crossingSql =
    "select r.name, " & classRank &
    " rank, min(ST_Distance(q.nm, ST_Transform(ST_Intersection(r.line, GeomFromText(:line, 4326)), q.srid))) d " &
    "from road r, " & inMetres & " q where " & inBox(
      "r.id", "road", "line", cornerMarks
    ) &
    " and r.name not in (select value from json_each(:but)) and ST_Intersects(r.line, GeomFromText(:line, 4326)) " &
    "group by r.name having d <= :radius order by min(rank), d, r.name limit 1"

proc roadsAlong*(
    st: Store, line: openArray[LonLat], withinM: float
): seq[tuple[name: string, metres: float]] {.raises: [StoreError].} =
  ## The roads that lie along the line (within `withinM` of it), with how much of the line each covers, the most first.
  ## The roads round it must be in the database (`ensureRoads`).
  if line.len < 2:
    return
  let b = boxOf(line, withinM)
  st.db.query(
    tuple[name: string, metres: float],
    alongSql,
    line = lineText(line),
    lon = line[0].lon,
    lat = line[0].lat,
    radius = withinM,
    west = b.minX,
    south = b.minY,
    east = b.maxX,
    north = b.maxY,
  )

proc roadCrossing*(
    st: Store,
    line: openArray[LonLat],
    near: LonLat,
    withinM: float,
    but: openArray[string],
): Option[string] {.raises: [StoreError].} =
  ## The road, not one of `but`, that crosses the line within `withinM` of the point: the most important (by its class),
  ## then the nearest; none if none does.  The roads round it must be in the database (`ensureRoads`).
  if line.len < 2:
    return
  let b = boxOf(line, 0.0)
  let found = st.db.query(
    tuple[name: string, rank: int, d: float],
    crossingSql,
    line = lineText(line),
    lon = near.lon,
    lat = near.lat,
    radius = withinM,
    but = $(%(@but)),
    west = b.minX,
    south = b.minY,
    east = b.maxX,
    north = b.maxY,
  )
  if found.len > 0:
    return some(found[0].name)

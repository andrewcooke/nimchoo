## Where the cycle routes come from: Waymarked Trails (`download/sources.routeTile`, `routeNames`), which draws the route
## relations of OpenStreetMap, the named routes (Mapocho 42k, EuroVelo 3) that the map's tiles leave out: a way of a
## route often has no name of its own.  All that is the source's own is here; the rest of the package asks only
## `routesOf` for the routes of a tile, as `Road`s whose class is the route's network (`LOC`, `REG`, `NAT`, `INT`: local
## to international).
##
## A tile (zoom 12, in web mercator) gives the pieces of the routes in it, each with the ids of the routes it is part of;
## a second request gives the names of those routes.  A route with no name (only a number) is left out.  The service's
## policy allows open-source, non-commercial use at a moderate rate, with the tiles cached (as they are: `roads.nim`)
## and a correct referrer (`download/fetch`): a commercial use of the program would need another source.

import std/[json, math, options, sequtils, strutils, tables]
import ../../../core/errors
import ../../resource/download/[fetch, handle, sources]
import ./tilefile

{.push raises: [].}

const
  routeZoom* = 12 ## the zoom of the service's tiles
  earthRadiusM = 6378137.0 ## of web mercator's sphere
  namesAtOnce = 50 ## the most routes whose names are asked for in one request
  routesKept* = "named cycle routes" ## what a tile's file keeps (`tilefile`)

type
  Piece* = object ## a line of a tile, and the routes it is part of
    routes*: seq[int64]
    points*: seq[tuple[lon, lat: float]]

  RouteName* = tuple[name, network: string] ## a route's name and network

func degrees(x, y: float): tuple[lon, lat: float] =
  ## A point of web mercator (metres) in degrees.
  (radToDeg(x / earthRadiusM), radToDeg(2 * arctan(exp(y / earthRadiusM)) - PI / 2))

func number(n: JsonNode): Option[float] =
  if n != nil and n.kind in {JInt, JFloat}:
    some(n.getFloat)
  else:
    none(float)

func lineOf(n: JsonNode): Option[seq[tuple[lon, lat: float]]] =
  ## The points of a line's coordinates; none if they are not pairs of numbers.
  if n == nil or n.kind != JArray:
    return none(seq[tuple[lon, lat: float]])
  var points: seq[tuple[lon, lat: float]]
  for p in n.elems:
    if p.kind != JArray or p.len < 2:
      return none(seq[tuple[lon, lat: float]])
    let (x, y) = (number(p.elems[0]), number(p.elems[1]))
    if x.isNone or y.isNone:
      return none(seq[tuple[lon, lat: float]])
    points.add degrees(x.get, y.get)
  some(points)

func idsOf(n: JsonNode): seq[int64] =
  if n != nil and n.kind == JArray:
    for i in n.elems:
      if i.kind == JInt:
        result.add i.getBiggestInt

proc piecesOf*(tileJson: string): Option[seq[Piece]] =
  ## The lines of a route tile (GeoJSON), with the routes each is part of; none if it is not a tile.  (Its other
  ## features, the guideposts, are points.)
  var tile: JsonNode
  try:
    tile = parseJson(tileJson)
  except JsonParsingError, ValueError, IOError, OSError:
    return none(seq[Piece])
  let features = tile{"features"}
  if features == nil or features.kind != JArray:
    return none(seq[Piece])
  var pieces: seq[Piece]
  for f in features.elems:
    let geometry = f{"geometry"}
    let properties = f{"properties"}
    if geometry == nil or properties == nil or geometry{"type"} == nil:
      return none(seq[Piece])
    let routes =
      idsOf(properties{"top_relations"}) & idsOf(properties{"child_relations"})
    let kind = geometry{"type"}.getStr
    var lines: seq[JsonNode]
    if kind == "LineString":
      lines = @[geometry{"coordinates"}]
    elif kind == "MultiLineString":
      let all = geometry{"coordinates"}
      if all == nil or all.kind != JArray:
        return none(seq[Piece])
      lines = all.elems
    else:
      continue
    for l in lines:
      let points = lineOf(l)
      if points.isNone:
        return none(seq[Piece])
      if points.get.len >= 2 and routes.len > 0:
        pieces.add Piece(routes: routes, points: points.get)
  some(pieces)

proc namesOf*(listJson: string): Option[Table[int64, RouteName]] =
  ## The names and networks of the routes a list gives (those with a name); none if it is not a list.
  var list: JsonNode
  try:
    list = parseJson(listJson)
  except JsonParsingError, ValueError, IOError, OSError:
    return none(Table[int64, RouteName])
  let results = list{"results"}
  if results == nil or results.kind != JArray:
    return none(Table[int64, RouteName])
  var names: Table[int64, RouteName]
  for r in results.elems:
    let (id, name, network) = (r{"id"}, r{"name"}, r{"group"})
    if id == nil or id.kind != JInt:
      return none(Table[int64, RouteName])
    if name != nil and name.kind == JString and name.getStr.strip.len > 0:
      let net = if network != nil and network.kind == JString: network.getStr else: ""
      names[id.getBiggestInt] = (name.getStr.strip, net)
  some(names)

func routesFrom*(pieces: seq[Piece], names: Table[int64, RouteName]): seq[Road] =
  ## The named routes' lines: a piece once for each named route it is part of.
  for p in pieces:
    for id in p.routes.deduplicate:
      if id in names:
        let n = names.getOrDefault(id)
        result.add Road(name: n.name, class: n.network, points: p.points)

proc failed(dl: Downloads, src: Source, arg, why: string) =
  dl.sink(
    DownloadEvent(kind: deFailed, source: src.name, url: urlFor(src, arg), why: why)
  )

proc routesOf*(dl: Downloads, x, y: int): seq[Road] {.raises: [DownloadError].} =
  ## The named cycle routes in tile `routeZoom/x/y`, fetched.
  let arg = $x & "/" & $y
  let what = "the cycle routes of tile " & $routeZoom & "/" & arg
  let tile = dl.fetchedBytes(routeTile, arg)
  if tile.isNone:
    raise dl.couldNot(what)
  let pieces = piecesOf(tile.get)
  if pieces.isNone:
    dl.failed(routeTile, arg, "the tile cannot be read")
    raise dl.couldNot(what)
  var ids: seq[int64]
  for p in pieces.get:
    for id in p.routes:
      if id notin ids:
        ids.add id
  var names: Table[int64, RouteName]
  var k = 0
  while k < ids.len:
    let batch = ids[k ..< min(ids.len, k + namesAtOnce)].mapIt($it).join(",")
    let list = dl.fetchedBytes(routeNames, batch)
    if list.isNone:
      raise dl.couldNot("the names of " & what)
    let got = namesOf(list.get)
    if got.isNone:
      dl.failed(routeNames, batch, "the list cannot be read")
      raise dl.couldNot("the names of " & what)
    for id, n in got.get:
      names[id] = n
    k += namesAtOnce
  routesFrom(pieces.get, names)

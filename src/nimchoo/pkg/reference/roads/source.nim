## Where the roads come from: OpenFreeMap's vector tiles (`download/sources.mapTiles`, `mapTile`), in the OpenMapTiles
## schema, whose layer `transportation_name` has the roads with their names, and `park` the parks and reserves (with
## their outlines: `parksOf`, from tiles of a lower zoom).  All that is the source's own is here; the
## rest of the package asks only `roadsOf` for the roads of a tile.
##
## The address of the tiles has the build of the map in it (`planet/20261214_190122_pt/14/x/y.pbf`), which changes each
## week while the old builds go: it is read from the map's TileJSON, once a run.  A road is kept if it has a name and is
## of a class a bike rides: the roads (motorways too, ridden on the shoulder outside the cities), service roads, tracks,
## bus lanes and cycleways (a `path` whose subclass is `cycleway`); a footway, steps, a cable car, a race track or a road
## still being built is not.

import std/[json, options, strutils]
import ../../../core/errors
import ../../library/vectortile/vectortile
import ../../resource/download/[fetch, handle, sources]
import ./tilefile

{.push raises: [].}

const
  roadZoom* = 14 ## the zoom of the tiles read: the most detailed the map has
  roadClasses = [
    "motorway", "trunk", "primary", "secondary", "tertiary", "minor", "service",
    "track", "busway",
  ] ## (a motorway is ridden on its shoulder outside the cities: Ruta 68)
  roadsKept* = (@roadClasses & "cycleway").join(" ")
    ## what a tile's file keeps (`tilefile`: a file that kept otherwise is fetched again)
  roadsLayer = "transportation_name"
  parkZoom* = 10
    ## the zoom of the tiles read for parks: a tile about 35 km across at Santiago, so that a reserve some way off is
    ## in the few tiles round a segment (the large ones are drawn at this zoom; a small park is not, and is not wanted)
  parksLayer = "park"
  parksKept* = "named parks" ## what a tile's file keeps (`tilefile`)

type MapTiles* = object ## the map's tiles, as one run asks for them
  dl: Downloads
  known: ref Option[string] ## the build of the map, once the TileJSON has said

func mapTilesOf*(dl: Downloads): MapTiles =
  MapTiles(dl: dl, known: new(Option[string]))

proc buildOf*(tileJson: string): Option[string] =
  ## The build of the map in the address of the tiles the TileJSON gives ("20261214_190122_pt"); none if it gives none.
  var address = ""
  try:
    let tiles = parseJson(tileJson){"tiles"}
    if tiles != nil and tiles.kind == JArray and tiles.len > 0 and
        tiles[0].kind == JString:
      address = tiles[0].getStr
  except JsonParsingError, ValueError, IOError, OSError, KeyError:
    return none(string)
  let prefix = urlFor(mapTiles) & "/"
  let suffix = "/{z}/{x}/{y}.pbf"
  if address.startsWith(prefix) and address.endsWith(suffix):
    let build = address[prefix.len ..< address.len - suffix.len]
    if build.len > 0 and build.allCharsInSet(IdentChars):
      return some(build)
  none(string)

proc failed(m: MapTiles, src: Source, arg, why: string) =
  m.dl.sink(
    DownloadEvent(kind: deFailed, source: src.name, url: urlFor(src, arg), why: why)
  )

proc build(m: MapTiles): string {.raises: [DownloadError].} =
  if m.known[].isNone:
    let json = m.dl.fetchedBytes(mapTiles)
    if json.isNone:
      raise m.dl.couldNot("where the map's tiles are")
    m.known[] = buildOf(json.get)
    if m.known[].isNone:
      m.failed(mapTiles, "", "it does not say where the tiles are")
      raise m.dl.couldNot("where the map's tiles are")
  m.known[].get

func parkOf(f: Feature, z, x, y, extent: int): seq[Road] =
  ## The feature's outlines (a ring a line), if it is a named park or reserve (its label, a point, is not kept).
  let name = f.text("name")
  if f.kind != gkPolygon or name.isNone:
    return
  for part in f.parts:
    var park = Road(name: name.get, class: f.text("class").get("park"))
    for p in part:
      park.points.add lonLat(z, x, y, extent, p)
    if park.points.len >= 4:
      result.add park

func roadOf(f: Feature, z, x, y, extent: int): seq[Road] =
  ## The feature's lines, if it is a named road of a class a bike rides.
  let name = f.text("name")
  let class = f.text("class")
  if f.kind != gkLine or name.isNone or class.isNone:
    return
  let kept =
    if class.get in roadClasses:
      class.get
    elif class.get == "path" and f.text("subclass") == some("cycleway"):
      "cycleway"
    else:
      return
  for part in f.parts:
    var road = Road(name: name.get, class: kept)
    for p in part:
      road.points.add lonLat(z, x, y, extent, p)
    result.add road

func roadsOfTile*(tile: string, x, y: int): seq[Road] {.raises: [VectorTileError].} =
  ## The roads a bike rides in tile `roadZoom/x/y`, from its bytes.
  for layer in readTile(tile, [roadsLayer]):
    for f in layer.features:
      result.add roadOf(f, roadZoom, x, y, layer.extent)

func parksOfTile*(tile: string, x, y: int): seq[Road] {.raises: [VectorTileError].} =
  ## The named parks and reserves in tile `parkZoom/x/y`, from its bytes, each outline a `Road` (a closed ring).
  for layer in readTile(tile, [parksLayer]):
    for f in layer.features:
      result.add parkOf(f, parkZoom, x, y, layer.extent)

proc tileOf(
    m: MapTiles, z, x, y: int, what: string
): string {.raises: [DownloadError].} =
  ## The bytes of tile `z/x/y`, fetched.
  let arg = m.build & "/" & $z & "/" & $x & "/" & $y
  let tile = m.dl.fetchedBytes(mapTile, arg)
  if tile.isNone:
    raise m.dl.couldNot(what & " of tile " & $z & "/" & $x & "/" & $y)
  tile.get

proc parksOf*(m: MapTiles, x, y: int): seq[Road] {.raises: [DownloadError].} =
  ## The named parks and reserves in tile `parkZoom/x/y`, fetched.
  let what = "the parks"
  let tile = m.tileOf(parkZoom, x, y, what)
  try:
    parksOfTile(tile, x, y)
  except VectorTileError as e:
    m.failed(
      mapTile,
      m.build & "/" & $parkZoom & "/" & $x & "/" & $y,
      "the tile cannot be read (" & e.msg & ")",
    )
    raise m.dl.couldNot(what & " of tile " & $parkZoom & "/" & $x & "/" & $y)

proc roadsOf*(m: MapTiles, x, y: int): seq[Road] {.raises: [DownloadError].} =
  ## The roads a bike rides in tile `roadZoom/x/y`, fetched.
  let what = "the roads"
  let tile = m.tileOf(roadZoom, x, y, what)
  try:
    roadsOfTile(tile, x, y)
  except VectorTileError as e:
    m.failed(
      mapTile,
      m.build & "/" & $roadZoom & "/" & $x & "/" & $y,
      "the tile cannot be read (" & e.msg & ")",
    )
    raise m.dl.couldNot(what & " of tile " & $roadZoom & "/" & $x & "/" & $y)

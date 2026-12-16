## Everything nch downloads, listed in one place: where from, what the file is, how big it may be.
## (Data that must travel with the program, or be pinned, is not downloaded.)
## A pattern's `{arg}` is replaced by the argument given when the source is fetched (a country code).
##
## A source's file is kept in the cache as it came (`skKept`), or handed to the caller and not kept (`skNotKept`): what
## only says where the rest is (a map's TileJSON, whose address changes with each build of the map), or what the caller
## keeps a part of in its own form (a vector tile, of which `roads` keeps the road lines).

import std/options

{.push raises: [].}

type
  FormatKind* = enum
    fkPlain ## kept as it comes
    fkZip ## a zip, which must hold an entry
    fkGzip ## a gzip file

  Format* = object ## What a source's file is, which is checked when it comes.
    case kind*: FormatKind
    of fkZip:
      entry*: string ## the entry the zip must hold
    of fkPlain, fkGzip:
      discard

  Keeping* = enum
    skKept ## kept in the cache as it came, and read from there after
    skNotKept ## handed to the caller, and fetched again when it is wanted again

  Source* = object
    name*: string
      ## also the directory of its files under `data/` in the cache (the caller's own, if not kept)
    url*: string ## the address, with `{arg}` where the argument goes
    format*: Format
    maxBytes*: int64
      ## a bigger file is refused (before it is fetched, if the server says)
    attribution*: string ## the licence and who to credit (also in NOTICE)
    why*: string
      ## what it is needed for, said before it is fetched (`{arg}` as in the others)
    label*: string
      ## a few words for the screen ("locations in CL"); `why` is for the log
    emptyMark*: Option[tuple[header, value: string]]
      ## how the server marks an empty answer that is a valid one (nothing there): an answer with no body is taken when it
      ## is a 204 (No Content) or carries this header with this value (the name in lower case); none: an empty answer is
      ## never taken (a server in trouble may answer with nothing, and a cache keep it).  Only for a source not kept: a
      ## kept file has something in it
    case keeping*: Keeping
    of skKept:
      file*: string ## the name of the file kept
    of skNotKept:
      discard

const
  geonamesCredit = "GeoNames (https://www.geonames.org), licensed under CC BY 4.0"
  openFreeMapCredit =
    "OpenFreeMap (https://openfreemap.org), OpenMapTiles (https://openmaptiles.org); data © OpenStreetMap contributors (https://www.openstreetmap.org/copyright), ODbL"

  waymarkedTrailsCredit =
    "Waymarked Trails (https://cycling.waymarkedtrails.org); data © OpenStreetMap contributors (https://www.openstreetmap.org/copyright), ODbL"

  geonamesCountry* = Source(
    name: "geonames",
    url: "https://download.geonames.org/export/dump/{arg}.zip",
    keeping: skKept,
    file: "{arg}.zip",
    format: Format(kind: fkZip, entry: "{arg}.txt"),
    maxBytes: 200 * 1024 * 1024,
    attribution: geonamesCredit,
    why: "names of places and mountains in {arg} to name climbs and activities",
    label: "locations in {arg}",
  )
    ## One country's places and features, by its ISO code ("CL"); the United States is the largest, 71 MB.

  naturalEarthCountries* = Source(
    name: "naturalearth",
    url:
      "https://naturalearth.s3.amazonaws.com/50m_cultural/ne_50m_admin_0_countries.zip",
    keeping: skKept,
    file: "ne_50m_admin_0_countries.zip",
    format: Format(kind: fkZip, entry: "ne_50m_admin_0_countries.shp"),
    maxBytes: 20 * 1024 * 1024,
    attribution: "Natural Earth (https://www.naturalearthdata.com), public domain",
    why: "country shapes, to infer country from position",
    label: "country outlines",
  )
    ## The outlines of the countries (1:50m, a shapefile in a zip of 0.8 MB): public domain, and valid polygons, which
    ## the GeoNames outlines were not (GEOS calls more than half of them invalid).

  geonamesCountryInfo* = Source(
    name: "geonames",
    url: "https://download.geonames.org/export/dump/countryInfo.txt",
    keeping: skKept,
    file: "countryInfo.txt",
    format: Format(kind: fkPlain),
    maxBytes: 5 * 1024 * 1024,
    attribution: geonamesCredit,
    why: "the list of countries, for their names and codes",
    label: "countries",
  ) ## The countries: ISO code, name, GeoNames id (32 KB).

  terrainTile* = Source(
    name: "terrain",
    url: "https://s3.amazonaws.com/elevation-tiles-prod/skadi/{arg}.hgt.gz",
    keeping: skKept,
    file: "{arg}.hgt.gz",
    format: Format(kind: fkGzip),
    maxBytes: 40 * 1024 * 1024,
    attribution:
      "Terrain Tiles (https://registry.opendata.aws/terrain-tiles/): Mapzen; SRTM and the other models listed in NOTICE",
    why: "the height of the ground in {arg}, for the altitude of rides",
    label: "terrain {arg}",
  )
    ## The height of the ground over one degree square, by its directory and name (`S34/S34W071`): SRTM at one arc-second
    ## as 3601 × 3601 big-endian 16-bit metres, gzipped (about 13 MB).  Kept in a directory of the same
    ## name, as on the server.

  mapTiles* = Source(
    name: "roads",
    url: "https://tiles.openfreemap.org/planet",
    format: Format(kind: fkPlain),
    maxBytes: 1024 * 1024,
    attribution: openFreeMapCredit,
    why: "where the current map's tiles are, for the names of roads",
    label: "the map's tiles",
    keeping: skNotKept,
  )
    ## The map's TileJSON (19 kB), which gives the address of its tiles: it changes with each build of the map (weekly),
    ## and the old ones go.

  mapTile* = Source(
    name: "roads",
    url: "https://tiles.openfreemap.org/planet/{arg}.pbf",
    format: Format(kind: fkPlain),
    maxBytes: 8 * 1024 * 1024,
    attribution: openFreeMapCredit,
    why: "the names of the roads in tile {arg}",
    label: "roads {arg}",
    emptyMark: some((header: "x-ofm-debug", value: "empty tile")),
    keeping: skNotKept,
  )
    ## A vector tile of the map (OpenMapTiles' layers), by the build of the map and the tile (`20261214_190122_pt/14/
    ## 8297/5635`): 726 kB in central Paris; the free service allows bulk downloads of up to 3,000 tiles, 4 at a time.  A
    ## build has no file for a tile with nothing in it, and the server answers such a tile with nothing, marked (its
    ## nginx configuration, `@empty_tile`): no bytes are a valid tile, of no layers.

  routeTile* = Source(
    name: "routes",
    url: "https://cycling.waymarkedtrails.org/api/v1/tiles/12/{arg}.json",
    format: Format(kind: fkPlain),
    maxBytes: 16 * 1024 * 1024,
    attribution: waymarkedTrailsCredit,
    why: "the cycle routes in tile {arg}",
    label: "cycle routes {arg}",
    keeping: skNotKept,
  )
    ## The pieces of the cycle routes in a tile of zoom 12 (`x/y`), as GeoJSON in web mercator, each with the routes it is
    ## part of (their ids, not their names): 240 kB in central Paris, 15 kB at most in Santiago.  The service's policy:
    ## open-source, non-commercial use at a moderate rate, tiles cached, a correct referrer.

  routeNames* = Source(
    name: "routes",
    url: "https://cycling.waymarkedtrails.org/api/v1/list/by_ids?relations={arg}",
    format: Format(kind: fkPlain),
    maxBytes: 4 * 1024 * 1024,
    attribution: waymarkedTrailsCredit,
    why: "the names of the cycle routes {arg}",
    label: "cycle route names",
    keeping: skNotKept,
  ) ## The names, refs and networks of the routes whose ids are given (`1,2,3`), as JSON.

func fill(pattern, arg: string): string =
  var i = 0
  while i < pattern.len:
    if pattern[i] == '{' and i + 5 < pattern.len + 1 and
        pattern[i ..< min(pattern.len, i + 5)] == "{arg}":
      result.add arg
      i += 5
    else:
      result.add pattern[i]
      inc i

func urlFor*(s: Source, arg = ""): string =
  ## The address, with `arg` put in where the template says.
  fill(s.url, arg)

func fileFor*(s: Source, arg = ""): string =
  ## The file name of a source that is kept, with `arg` put in.
  case s.keeping
  of skKept:
    fill(s.file, arg)
  of skNotKept:
    raiseAssert "a source that is not kept has no file: " & s.name

func entryFor*(s: Source, arg = ""): Option[string] =
  ## The name of the entry in the zip, with `arg` put in (none if the file is not a zip).
  case s.format.kind
  of fkZip:
    some(fill(s.format.entry, arg))
  of fkPlain, fkGzip:
    none(string)

func whyFor*(s: Source, arg = ""): string =
  ## Why it is wanted (said when it is fetched), with `arg` put in.
  fill(s.why, arg)

func labelFor*(s: Source, arg = ""): string =
  ## A short name for the screen, with `arg` put in.
  fill(s.label, arg)

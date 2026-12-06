## Everything nch downloads, listed in one place: where from, what the file is, how big it may be.
## (Data that must travel with the program, or be pinned, is not downloaded.)
## A pattern's `{arg}` is replaced by the argument given when the source is fetched (a country code).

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

  Source* = object
    name*: string ## also the directory of its files under `data/` in the cache
    url*: string ## the address, with `{arg}` where the argument goes
    file*: string ## the name of the file kept
    format*: Format
    maxBytes*: int64
      ## a bigger file is refused (before it is fetched, if the server says)
    attribution*: string ## the licence and who to credit (also in NOTICE)
    why*: string
      ## what it is needed for, said before it is fetched (`{arg}` as in the others)
    label*: string
      ## a few words for the screen ("locations in CL"); `why` is for the log

const
  geonamesCredit = "GeoNames (https://www.geonames.org), licensed under CC BY 4.0"

  geonamesCountry* = Source(
    name: "geonames",
    url: "https://download.geonames.org/export/dump/{arg}.zip",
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
    file: "{arg}.hgt.gz",
    format: Format(kind: fkGzip),
    maxBytes: 40 * 1024 * 1024,
    attribution:
      "Terrain Tiles (https://registry.opendata.aws/terrain-tiles/): Mapzen; SRTM and the other models listed in NOTICE",
    why: "the height of the ground in {arg}, for the altitude of rides",
    label: "terrain {arg}",
  )
    ## The height of the ground over one degree square, by its directory and name (`S34/S34W071`): SRTM at one arc-second
    ## as 3601 × 3601 big-endian 16-bit metres, gzipped (about 13 MB; dev/terrain.md).  Kept in a directory of the same
    ## name, as on the server.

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
  ## The file name, with `arg` put in.
  fill(s.file, arg)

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

## The roads of a tile as they are kept in the cache: a text file of our own (`data/roads/14/x/y.txt`), whatever the
## source, a line for each road's line: its class, its name and its points, separated by tabs (`minor	Avenida Holanda
## -70.6043,-33.4256 -70.6041,-33.4249`).  Pure.

import std/[options, strutils]

{.push raises: [].}

type Road* = object ## a named road's line, in a tile
  name*: string
  class*: string ## as the map gives it ("primary", "minor"), or "cycleway"
  points*: seq[tuple[lon, lat: float]]

func clean(s: string): string =
  ## (a tab or a line break in a name would break the line)
  s.multiReplace(("\t", " "), ("\n", " "), ("\r", " "))

func roadsText*(roads: openArray[Road]): string =
  ## The file's text.
  for r in roads:
    result.add clean(r.class) & "\t" & clean(r.name) & "\t"
    for i, p in r.points:
      if i > 0:
        result.add " "
      result.add formatFloat(p.lon, ffDecimal, 6) & "," &
        formatFloat(p.lat, ffDecimal, 6)
    result.add "\n"

func parseRoads*(text: string): Option[seq[Road]] =
  ## The roads of a file; none if it is not one (damaged: it is fetched again).
  var roads: seq[Road]
  for line in text.splitLines:
    if line.len == 0:
      continue
    let fields = line.split('\t')
    if fields.len != 3 or fields[0].len == 0 or fields[1].len == 0:
      return none(seq[Road])
    var road = Road(class: fields[0], name: fields[1])
    for p in fields[2].splitWhitespace:
      let xy = p.split(',')
      if xy.len != 2:
        return none(seq[Road])
      try:
        road.points.add (parseFloat(xy[0]), parseFloat(xy[1]))
      except ValueError:
        return none(seq[Road])
    if road.points.len < 2:
      return none(seq[Road])
    roads.add road
  some(roads)

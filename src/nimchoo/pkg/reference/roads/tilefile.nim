## The roads of a tile as they are kept in the cache: a text file of our own (`data/roads/14/x/y.txt`), whatever the
## source.  Its first line says what was kept of the tile (`kept	trunk primary ...`: when that changes, the file is
## stale and the tile is fetched again), then a line for each road's line: its class, its name and its points, separated
## by tabs (`minor	Avenida Holanda	-70.6043,-33.4256 -70.6041,-33.4249`).  Pure.

import std/[options, strutils]

import ../../library/geo/position

{.push raises: [].}

type Road* = object ## a named road's line, in a tile
  name*: string
  class*: string ## as the map gives it ("primary", "minor"), or "cycleway"
  points*: seq[Position]

func clean(s: string): string =
  ## (a tab or a line break in a name would break the line)
  s.multiReplace(("\t", " "), ("\n", " "), ("\r", " "))

const keptTag = "kept"

func roadsText*(roads: openArray[Road], kept: string): string =
  ## The file's text, of a tile filtered as `kept` says.
  result = keptTag & "\t" & clean(kept) & "\n"
  for r in roads:
    result.add clean(r.class) & "\t" & clean(r.name) & "\t"
    for i, p in r.points:
      if i > 0:
        result.add " "
      result.add formatFloat(p.lon, ffDecimal, 6) & "," &
        formatFloat(p.lat, ffDecimal, 6)
    result.add "\n"

func parseRoads*(text: string, kept: string): Option[seq[Road]] =
  ## The roads of a file of a tile filtered as `kept` says; none if it is not one (damaged, or filtered otherwise: it is
  ## fetched again).
  var roads: seq[Road]
  let lines = text.splitLines
  if lines.len == 0 or lines[0] != keptTag & "\t" & clean(kept):
    return none(seq[Road])
  for line in lines[1 .. ^1]:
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

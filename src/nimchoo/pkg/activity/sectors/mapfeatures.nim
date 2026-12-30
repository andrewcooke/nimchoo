## The gates of sectors as GeoJSON features for the map's frames (`mapframes.nim`).  A feature says what it is in a
## property `kind` ("gate"), and the kind of its sector in `sector` and `sectors` (one and many: "climb", "climbs"); it
## carries only facts, never colours or widths: the frame's drawing decides how things look.  Pure.

import std/[json, strutils]

{.push raises: [].}

type
  Kinded* = object ## a sector, named as shown, with its kind's names
    id*: int64
    name*: string ## as shown: "Farellones₃"
    one*, many*: string ## the kind's names: "climb", "climbs"

  GateLine* = object ## one gate of a sector, drawn as a short line across the road
    sector*: Kinded
    start*: bool ## the start gate; else the finish gate
    ends*: array[2, tuple[lon, lat: float]]

func pt(p: tuple[lon, lat: float]): string =
  "[" & formatFloat(p.lon, ffDecimal, 6) & "," & formatFloat(p.lat, ffDecimal, 6) & "]"

func sectorProps(s: Kinded): string =
  ",\"id\":" & $s.id & ",\"name\":" & escapeJson(s.name) & ",\"sector\":" &
    escapeJson(s.one) & ",\"sectors\":" & escapeJson(s.many)

proc gateFeature*(g: GateLine): string =
  ## One feature, on one line: a gate as a LineString.  Properties: kind ("gate"), the sector's (id, name, sector,
  ## sectors), end ("start" or "finish").
  "{\"type\":\"Feature\",\"properties\":{\"kind\":\"gate\"" & sectorProps(g.sector) &
    ",\"end\":" & escapeJson(if g.start: "start" else: "finish") &
    "},\"geometry\":{\"type\":\"LineString\",\"coordinates\":[" & pt(g.ends[0]) & "," &
    pt(g.ends[1]) & "]}}"

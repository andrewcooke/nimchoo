## Segments: the stretches of road ridden often, found in the rides and named by their roads.
##
## **Found** (`detect.nim`, `automaton.nim`, `work.nim`; the task `segments` of `upkeep/tasks`, after an import): each
## ride is the path of 400 m cells it went through (`route_cell`, coarsened); the candidates are the paths that many
## rides went along whole (maximal at 20, 10, 5 or 3 rides: no path one cell longer is ridden by as many), and they are
## chosen best first (rides × length), whole, each unless much of it was chosen already.  The choice is made again from
## all the rides at each import, and the same rides give the same choice, whatever their order; the stored segments
## are made to match it (those of paths no longer chosen deleted, those newly chosen made, their routes cut from the
## ride along them of median length, unless half of it lies along a climb).  The rides of every user find them together,
## as the climbs.  A segment is a sector (`sectors`, which has its route, name and efforts) with a row in `segment`;
## `segment` and `segment_unmade` are the tables this package owns.
##
## **Named** (`naming.nim`, the task `segment-names`) by the road along most of it and the roads that cross at its ends
## (`roads`: OpenStreetMap's, fetched by the tile where they are needed and kept): "Avenida Holanda: Luis Thayer Ojeda →
## Avenida Los Leones"; with no road, by what it is in or near (`sectors/lastresort.nim`).  The segments are a kind of
## sector (`sectorkind.nim`, to `sectors/kinds`): the efforts section of the summary (`sectors`) describes them, the
## selected first.
##
## **The segments are a subject** (`subject.nim`): each user has a segments selection (their rows of `sectors/chosen`,
## `chosen.nim`), which an import makes the segments of the new activities (`imported.nim`, to `importer/after`), as the
## climbs selection is the climbs', and which the map shows (`nch map segments`: `mapframes.nim`).

import ../../../core/[extension, manifest]
import ../../spine/importer/after
import ../../registry/upkeep/upkeep
import ./[imported, kept, mapframes, sectorkind, subject]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(upkeepPoint, segmentsTask),
    contribute(upkeepPoint, segmentNamesTask),
    contribute(afterImportPoint, selectNewSegments),
    subject.contribution(),
    sectorkind.contribution(),
  ] & mapframes.contributions()

const package* = Package(
  depends: @[
    "activities", "cache", "db", "geo", "importer", "map", "names", "profiling", "ride",
    "roads", "sectors", "series", "subject", "ui", "upkeep", "user",
  ],
  fragments: @[fragment("001-schema.sql")], # segment, segment_unmade
  contributes: contributions,
)

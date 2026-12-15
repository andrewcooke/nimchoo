## Sectors: the stretches of road ridden often, found in the rides and named by their roads.
##
## **Found** (`detect.nim`, `work.nim`; the task `sectors` of `upkeep/tasks`, after an import): the cells the rides went
## through (`route_cell`), coarsened to 200 m, give the steps from cell to cell that at least ten rides made (a weak
## branch beside a strong one is noise, as a track along the edge of a cell jitters); the steps are joined into chains
## between the junctions, and a chain of 500 m or more is made a sector, its route cut from the ride through it of median
## length, unless half of it lies along a stored segment already (a climb, or a sector found before).  Each chain is
## looked at once (`sector_chain`); a sector is only made, never changed, and the rides of every user find them
## together, as the climbs.  A sector is a segment (`segments`, which has its route, name and efforts) with a row in
## `sector`; `sector` and `sector_chain` are the tables this package owns.
##
## **Named** (`naming.nim`, the task `sector-names`) by the road along most of it and the roads that cross at its ends
## (`roads`: OpenStreetMap's, fetched by the tile where they are needed and kept): "Avenida Holanda: Luis Thayer Ojeda →
## Avenida Los Leones"; with no road, by what it is in or near (`segments/lastresort.nim`).  The sectors are a kind of segment (`segmentkind.nim`, to `segments/kinds`): the efforts section
## of the summary (`segments`) describes them.

import ../../../core/[extension, manifest]
import ../../registry/upkeep/upkeep
import ./[kept, segmentkind]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(upkeepPoint, sectorsTask),
    contribute(upkeepPoint, sectorNamesTask),
    segmentkind.contribution(),
  ]

const package* = Package(
  depends: @[
    "db", "geo", "importer", "names", "profiling", "ride", "roads", "segments",
    "series", "ui", "upkeep", "user",
  ],
  fragments: @[fragment("001-schema.sql")], # sector, sector_chain
  contributes: contributions,
)

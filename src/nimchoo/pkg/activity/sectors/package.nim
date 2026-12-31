## Sectors: stretches of road that rides are matched to, with the efforts over them and their ranks.
##
## An internal name, for what climbs and segments share: a person sees a climb or a segment, each with its own command.
##
## A sector is a stretch of road shared by every user, a copy with its own route (`sector`), and the efforts are a
## ride's passes over it, gate to gate (`effort`).  This package has what every sector has, whatever its kind: matching
## a ride to it (`match.nim`: the gates, the cells round them, `sector_gate_cell`, and the efforts; `efforts.nim`: every
## ride matched once to every sector, by the task `efforts` of `upkeep/tasks` and as a sector is made, `efforts_done`),
## its route (`routes.nim`), its number among those that share its name (`ordinal.nim`, `sector_name_number`) and
## showing it by name (`display.nim`, `shown.nim`), renaming and retiring (`edit.nim`), how much two overlap
## (`overlap.nim`), making and deleting sectors (`make.nim`), the selections of each kind (`chosen.nim`,
## `sector_selection`), the last resort of their naming (`lastresort.nim`: the park they are in, the hill, the park or
## the town they are near) and the ranks of the listing (`ranks.nim`: a user's attempts, and their bests by period).
##
## **The command of every kind** (`nch climbs`): its command line (`params.nim`) and what it does (`kindcommand.nim`),
## made from what the kind has of its own (`params.SectorCommand`: its own criteria, actions and deleting, its values,
## how it names one; a list brings up to date first the work of what it reads), so a kind's command module only declares
## it.  Its pieces: finding the sectors of a kind by name, only among its own (`byname.nim`: one by the whole name,
## those whose names hold a text, completion), by criteria (`found.nim`: names, the selected rides, a place, the ranges
## of its values, retired; the kind's own criteria are conditions it adds), the keys of `--sort` (`sorting.nim`), its
## selection in an order (`chosen.nim`), and the listing with each sector's times and ranks (`listing.nim`).  A kind
## says its table and its own order (`kinds.nim`: `source`, written by its package, which may read its table, and
## `natural`).
##
## **A sector's kind is the table of another package that holds it**, an extension table keyed by `sector_id` (deleted
## with the sector by cascade), never a column here: now two kinds, a climb (`climbs`) and a segment (`segments`).  A
## package that makes sectors calls `make.nim` (only this package writes its tables) and adds its own row in the same
## transaction, and contributes what `subject.nim` makes of its kind (`sectorContributions`): the kind itself, to the
## point `sectors/kinds` (`kinds.nim`: how its sectors are described), its sectors as a subject, the sections and the
## small map of their summary, and its selection after an import (`imported.nim`: those that the new activities rode).
##
## **The efforts of a ride are a section of the summary of an activity** (`summarysection.nim`, to `summary/sections`):
## a table for each kind, each effort with its time and its places among the rider's efforts on the sector by period,
## and their medals (`ranks`, which ranks them), and when it was ridden, which the window shows on the ride's profile.
##
## **The efforts on a sector are a section of the summary of its kind** (`attemptsection.nim`: offered by each kind's
## package to the summary of its subject): the selected sectors one by one, each titled as its kind
## describes it, then the user's efforts on it, the fastest first, each with the places it has in its ride's summary
## (`ranks.standingsIn`) and its ride, those of the selected rides in the selection's colour.
##
## **The profile of a sector is a section above them** (`profilesection.nim`, `effortpicture.nim`), offered likewise:
## there is none of the road itself (one calculated from the rides would be smoother than any), so it is that of the
## effort the cursor is on, every effort drawn in the same frame, as wide as the window, so that where the rides differ
## is seen.  Under it are two rows with how far ahead or behind it was at each place (`gap.nim`: matched by position, in
## the theme's scale `effort`), beside the effort of the ride the summary was opened from, or the fastest.
##
## **The small map of a sector** (`mapinset.nim`, offered likewise, to `summary/insets`; drawn by `smallmap`) is three
## times as large as it, over the roads that the user has ridden there, and the ride of the effort that the cursor is
## on.
##
## **On the map of the activities** (`mapplaces.nim`) the page is given those that are selected and that they rode,
## each named as its kind says (`SectorKind.name`), with its gates and where the rides were on it.

import ../../../core/[extension, manifest]
import ../../registry/upkeep/upkeep
import ./[efforts, kinds, mapplaces, summarysection]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(upkeepPoint, effortsTask), summarysection.contribution()] &
    mapplaces.contributions()

const package* = Package(
  depends: @[
    "activities", "altitude", "db", "time", "fold", "geo", "importer", "ranks",
    "selection", "summary", "tags", "ui", "user", "map", "ride", "series", "upkeep",
    "profiling", "lookup", "names", "roads", "subject", "near", "args", "groups",
    "smallmap",
  ],
  fragments: @[
    fragment("001-schema.sql")
      # sector.name_was: a forgotten name, for its number
      # sector, effort, sector_gate_cell (the cells round the gates: a trigger fills it), sector_name_number,
      # efforts_done (the activities matched)
  ],
  defines: @[
    pointDecl(
      sectorKindPoint,
      ptkVariant,
      summary =
        "the kinds of sector, from the packages whose tables make them: how their sectors are described",
    )
  ],
  contributes: contributions,
)

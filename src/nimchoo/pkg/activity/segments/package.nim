## Segments: the stretches of road ridden often, found in the rides and named by their roads.
##
## **Found** (`detect.nim`, `automaton.nim`, `work.nim`; the task `segments` of `upkeep/tasks`, after an import): each
## ride is the path of 400 m cells it went through (`route_cell`, coarsened); the candidates are the paths that many
## rides went along whole (maximal at 20, 10, 5 or 3 rides: no path one cell longer is ridden by as many), with one lap
## of any that goes round again; and they are chosen best first (rides × length), whole, each unless it is about the
## same as one chosen before (more than a fifth of the shorter in common, and the longer no more than half as long
## again): a part of a long route is a segment too. The choice is made again from all the rides at each import, and the
## same rides give the same choice, whatever their order; the stored segments are made to match it (those of paths no
## longer chosen deleted, unless retired or named by hand; those newly chosen made, their routes cut from the ride
## along them of median length, unless half of it lies along a climb or a segment about as long that is kept for its
## name).  The rides of every user find them together, as the climbs.  A segment is a sector (`sectors`, which has its
## route, name and efforts) with a row in `segment`; `segment` and `segment_unmade` are the tables this package owns.
##
## **Named** (`naming.nim`, the task `segment-names`) by the road along most of it and the roads met at its ends
## (`roads`: OpenStreetMap's, fetched by the tile where they are needed and kept): "Avenida Holanda: Luis Thayer Ojeda →
## Avenida Los Leones"; with no road, by what it is in or near (`sectors/lastresort.nim`).  The segments are a kind of
## sector (`sectorkind.nim`, to `sectors/kinds`): the efforts section of the summary (`sectors`) describes them, the
## longest first.
##
## **The segments are a subject** (`subject.nim`): each user has a segments selection (their rows of `sectors/chosen`),
## which an import makes the segments of the new activities (`imported.nim`, to `importer/after`), as the climbs
## selection is the climbs', and which the views show (`nch map segments`: `mapframes.nim`; the summary: each segment
## and your efforts on it, `sectors/attemptsection.nim`).
##
## **`nch segments`** (`command.nim`) is the command of every kind of sector (`sectors/kindcommand.nim`), with nothing
## of their own: the selection, or those criteria find, with each one's times and ranks; `--retire`, `--unretire`;
## `--rename NEW` to name the one found, `--auto` to name them again.  **The segment's values** (`segmentvalues.nim`, to
## `subject/values`): its length, efforts and rides (how many rides went along it, by everyone: the default order, the
## most ridden first), each a range option and a key of `--sort`.

import ../../../core/[extension, manifest]
import ../../spine/importer/after
import ../../registry/upkeep/upkeep
import ./[command, imported, kept, mapframes, sectorkind, segmentvalues, subject]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(upkeepPoint, segmentsTask),
    contribute(upkeepPoint, segmentNamesTask),
    contribute(afterImportPoint, selectNewSegments),
    sectorkind.contribution(),
  ] & subject.contributions() & mapframes.contributions() & segmentvalues.contributions()

const package* = Package(
  depends: @[
    "activities", "cache", "db", "geo", "importer", "map", "names", "profiling", "ride",
    "roads", "sectors", "series", "subject", "summary", "ui", "upkeep", "user", "args",
  ],
  fragments: @[fragment("001-schema.sql")], # segment, segment_unmade
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "the segments selection (or the segments found), with times and ranks",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  contributes: contributions,
)

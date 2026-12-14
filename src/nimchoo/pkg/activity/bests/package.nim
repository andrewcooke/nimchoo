## Bests: each ride's fastest stretch over set distances and heights climbed, ranked by period.
##
## **The targets** (`targets.nim`, written once): 10, 25, 50, 75, 100 and 150 km of the ride's distance, and +500,
## +750, +1000, +1250 and +1500 m climbed.  **A ride's best over a target** is the stretch of it that covers the target
## in the least time, stops included (`windows.nim`: two pointers over the running total, the end interpolated so that it
## covers the target exactly).  The distance is the ride's running distance, as the import stored it (`ride/finish.runningDistance`); the height
## climbed is `altitude`'s running total (`climbing`), by the same method as the ride's ascent.
##
## **Kept** in `best` (a row for each target a ride reaches) and `bests_done` (the rides looked at), the tables this
## package owns, by the task `bests` (`kept.nim`, the point `upkeep/tasks`: after `terrain`; an import runs it, and the
## summary asks for it).  A ride with positions and not yet the heights of the ground under them waits.
##
## **A section of the summary of an activity** (`summarysection.nim`, to `summary/sections`): a row
## for each target the ride reached, its time, where in the ride it began (the distance and the time from the start)
## and its places among the rider's bests over the target, with their medals (`ranks`).
##
## **A value of the activities** (`besttime.nim`, to `subject/values`), of one item, the target: `nch activities
## --best-time 50km ..1h40m`, `--sort best-time:+1000m` (the fastest first), and a column of each ride's best.

import ../../../core/[extension, manifest]
import ../../registry/upkeep/upkeep
import ./[besttime, kept, summarysection]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(upkeepPoint, bestsTask),
    summarysection.contribution(),
    besttime.contribution(),
  ]

const package* = Package(
  depends: @[
    "altitude", "db", "importer", "lookup", "ranks", "readings", "series", "subject",
    "summary", "ui", "upkeep", "user",
  ],
  fragments: @[
    fragment("001-schema.sql")
      # best: a ride's best time over each target; bests_done: the rides looked at
  ],
  contributes: contributions,
)

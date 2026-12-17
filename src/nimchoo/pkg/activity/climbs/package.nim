## Climbs: found in the rides, named, and ranked.
##
## The climbs are found in the rides, from their altitude (`altitude`: the device's and the terrain's blended), once (after an import, which works out those of every activity not yet looked at, about a
## minute for two thousand rides; the import and `nch climbs` do any that are still lacking; `nch map` only says so) and kept: a climb is a sector (`sectors`, which has its route, name and efforts) with a row in `climb`, its gain, gradient and category; `climb` and `climbs_done` are the tables this package owns.
## A ride that goes over part of a climb but not all of it makes a climb of its own.  Climbs are shared by all users; a climb
## is never deleted one at a time (`--retire` hides it, and `--duplicates` finds the near copies to hide), only all
## together (`climbs --all --delete`).
##
## **Describing a climb**: `Cerro San Luis₄  4 0.5km +89m 17.8%` (name, category, length, gain,
## gradient).  A name shared by several climbs carries a **kept number as a subscript** (`sector.name_n`, given when the climb
## gets its name, never renumbered and never given twice: `sectors/ordinal.nim`), typed as `Cerro San Luis₄`, `Cerro San Luis 4` or `Cerro San Luis4`.  In `nch climbs`
## (`command.nim`: the command of every kind of sector, `sectors/kindcommand.nim`, with what the climbs have of their
## own) the summary follows: the best of the selected rides, then in each period (`ranks`: all time and the last twelve months,
## then up to that best and the twelve months before it) the best and that one's place (`3/12`, with its medal), and the
## attempts; `--everyone` swaps it for the leaderboard (riders, fastest and who, your best's place among each person's
## best); the two are never shown together, are worked out when asked for and never stored.  `-v` lists the attempts.  The selection chooses the climbs,
## never the attempts.  The climbs' own criteria are their categories and their near copies (`params.nim`, `copies.nim`:
## `--duplicates`, listed together, and the `ACTION` `--distinct`); `--all --delete` is theirs too.  **The climb's values** (`climbvalues.nim`, to `subject/values`): the gain, length, gradient and
## efforts, each a range option (`--gain 100m..`, with `previous~10%`: the one selected climb, and `latest~10%`: the climb
## ridden most recently of those the other criteria find) and a key of `--sort`; a value used that the description lacks
## is a column of its own, and a value with a total is summed on the last line.
##
## Offers `--climbs TEXT...` to `nch activities` (the point `activities/criteria`): the activities that have an effort on a
## climb whose name holds the text.  Offers the activities the value `climb-time` (`climbtime.nim`), of one climb: `nch
## activities --climb-time farellones₂ ..1h50m`, `--sort climb-time:farellones₂` (the fastest first), and a column of the
## times of each ride's efforts on it.  Offers the frame `climbs` of the activities to the map (`mapframes.nim`; their gates and efforts are
## `sectors`' frames).
## Keeps the climbs and their names up to date (`kept.nim`, the tasks `climbs` and `climb-names` of `upkeep/tasks`: an
## import runs them, and `nch climbs` and the value `climb-time` ask for them first).  Contributes to `importer/after`
## (`imported.nim`): the climbs of the new activities are the climbs selection; and to `names/landmarks`: a landmark made or
## deleted forgets the names of the climbs that top out in it.
##
## **The climbs are a subject** (`subject.nim`): each user has a climbs selection (their rows of
## `sectors/chosen`), which `nch climbs` lists and the views show (`nch map climbs`, `nch calendar climbs`: `mapframes.nim`,
## `calendarframe.nim`; `nch summary climbs`: each climb and your efforts on it, `sectors/attemptsection.nim`).  The climbs are a kind of sector (`sectorkind.nim`, to `sectors/kinds`): the
## efforts section of the summary (`sectors`) describes them, the selected first.

import ../../../core/[extension, manifest]
import ../../spine/importer/after
import ../../reference/names/changes
import ../../registry/upkeep/upkeep
import ../activities/criterion
import
  ./[
    calendarframe, climbtime, climbvalues, command, criterion, imported, kept,
    mapframes, sectorkind, subject,
  ]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(activityCriterionPoint, climbCriterion),
    contribute(upkeepPoint, climbsTask),
    contribute(upkeepPoint, climbNamesTask),
    contribute(landmarkChangePoint, climbNamesChange),
    contribute(afterImportPoint, selectNewClimbs),
    sectorkind.contribution(),
    calendarframe.contribution(),
    climbtime.contribution(),
  ] & subject.contributions() & mapframes.contributions() & climbvalues.contributions()

const package* = Package(
  depends: @[
    "activities", "altitude", "args", "cache", "calendar", "db", "fold", "geo",
    "groups", "importer", "map", "names", "profiling", "roads", "sectors", "selection",
    "series", "subject", "summary", "time", "ui", "upkeep", "user",
  ],
  fragments: @[
    fragment("001-schema.sql") # climb (what makes a sector a climb), climbs_done
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "the climbs selection (or the climbs found), with times and ranks",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  contributes: contributions,
)

## Tags: small labels on activities ("bike:cotic", "sport:cycling:road"), to choose them by.
##
## This package holds the tables and what a tag is:
##
## * **A tag** (`Tag`) is letters, digits, `-`, `_` and `:`, and does not start with `-` (it would read as an option).
##   `key:value` is a convention, read only for the sport (`sport:`) and the devices (`unit:`, `sensor:`, and `bike:` to
##   compare a ride with those on the same bike).  A **pattern** (`TagPattern`) may also hold `*`, which matches
##   anything (`bike:*`).
## * **A tag is folded** (lower case, no accents: `fold`) when it is read, as `--names` matches, so that one written in
##   any case or with accents is the same tag, kept and shown folded: `Bike:Montaña` is `bike:montana`.  A pattern is
##   folded as a tag is.  Several patterns are "and": an activity has a tag matching each (`tagsSql`).
## * **The tables**: `tag`, each tag once, and `activity_tag`, the tags of each activity; read by name through the view
##   `tagged`.  A tag goes when its activity does, and a tag no activity has goes too.
## * **An import gives tags** (`step.nim`, an import step contributed to `importer/steps`): the sport, as
##   `sport:SPORT:SUB-SPORT` (`sport:cycling:road`), or `sport:SPORT` when the sub-sport is not recorded or "generic";
##   what recorded it, as the file names them: the head unit, `unit:edge_130_plus`, and each kind of sensor outside it,
##   `sensor:bike_speed`.
## * **A sensor that seems to have stopped** (`devices.nim`): a kind that every ride before it in the 30 days before had
##   (at least two of them; those with the same `bike:` tags, or none, and sport) and it has not.  Worked out when
##   shown, from the tags: in the ride's summary (`activities` shows it under the tags), and as warnings after an import
##   (contributed to `importer/after`) of a sensor still missing: from the latest ride of a group with a new ride, last
##   seen within the 30 days before it (missing for longer, it is taken to be gone).
## * **The sport is the `sport:` tag**, and nothing else (the importer keeps no column of it): `sport.nim` reads it, for
##   every command that shows an activity's sport.  The user may change it (`sport:cycling:gravel`).
##
## * **`nch tags`** (`command.nim`, `params.nim`, `found.nim`): the tags with how many activities have each; `--add`,
##   `--delete` (asks), `--rename` (a merge is said, and asked).  It follows the steps of `nch activities`, with tags in
##   place of activities: no criteria, the selection; `--names` a criterion over all the activities, `--within` over the
##   selected.
##
## * **Tags are a subject** (`subject.nim`): the tags of the selection, one by one, for the summary,
##   where a ride's tag opens its page (the rides with it: the activities package's).
##
## `activities --tags` chooses activities by them, and shows them with `-v`; an import gives them from the sport and
## from a template in its path (`importer/paths.nim`).

import ../../../core/[extension, manifest]
import ../../spine/importer/[after, steps]
import ./[command, devices, step, subject]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(importStepPoint, tagsStep),
    contribute(afterImportPoint, missingAfterImport),
    subject.contribution(),
  ]

const package* = Package(
  depends: @[
    "args", "db", "fold", "importer", "ride", "selection", "subject", "time", "ui",
    "upkeep", "user", "warnings",
  ],
  fragments: @[
    fragment("001-schema.sql") # tag, activity_tag: the tags and those of the activities
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "the tags of the activities: show them, add, remove and rename them",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  contributes: contributions,
)

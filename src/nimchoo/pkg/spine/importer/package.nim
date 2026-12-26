## Putting the activities of files (FIT) into the database, and describing them.
##
## This package owns the tables `file`, `activity_all`, `ride_break`, `route`, `route_cell` and `seen_file`, and the
## view `activity`: the activities that are not retired, which is what every other package reads (and the only place a
## retired activity needs thinking of is what must see it: the importer's own work, and `nch activities --retired`).  An
## activity's riding is cut by its breaks, each of a kind (`ride/stretch.nim`: manual, carried, pause, error), and each
## user takes the kinds it needs: the stretches of riding (`riding.readStretches`, for the climbs and the impulses) end
## at manual, carried and error.  What a device measured each second (the positions after the cleaning of
## `ride/clean.nim`, the heart rate, the speed ...) is not kept here: the importer hands it to its steps (`StepInput`),
## and `series` stores it.  A file is read by its format's reader (`readers.nim`: FIT's is `fit/activity.nim`) into a
## ride's recording, and `ride` makes the activities of it (`importer.decodeFile`).
##
## * **`nch import PATH...`.**  A path is a file or a directory searched for the files it reads (`readers.nim`: a format
##   is an extension, `*.fit`; `walk.nim`: links to files and directories are followed, a directory is entered once, so
##   a loop ends and a file reached twice is one), or a template (`paths.nim`: `{name}`, `{}` and `*` in its parts)
##   whose catches are given to the import steps with each file (`PathLabel`: `tags` makes tags of them).  A file whose
##   path, size and modification time are as when it was last seen is skipped unread (`--slow` reads everything); a file
##   with content already imported is a duplicate; a file that cannot be read is reported and the others carry on.  One
##   transaction per file, files decoded on several threads and written by one, in order.  What happened is written to
##   the log in full, and shown on the screen as the one line of every step (`vocabulary.progressLine`), which follows
##   the run.  Then what is kept is brought up to date (`upkeep/tasks`: the terrain, the climbs, the names, through
##   `named.nim`: the name is a column of `activity`), and the packages that asked do their part with the new activities
##   (`importer/after`).
## * **Extension points.**  `importer/steps`: what a package adds to the reading of each file (`series` writes the
##   readings: position, altitude, heart rate, speed and the rest), without the importer knowing about it.
##   `importer/after`: what a package does with the activities an import has just made (`selection` makes them the
##   selection, `climbs` their climbs the climbs selection).
## * **Describing an activity**: an activity is said the same way wherever it appears, like `__str__`, by
##   `describe.nim`: `2020-08-14 06:01  cycling  36.7km 1h41m  Providencia / Lo Barnechea and back` (start, sport,
##   distance, active time, then where it started and what it is called, joined by " / "); verbose adds the sub-sport
##   and the path of the file.  In a table the parts are cells, headed `start`, `sport`, `distance`, `active`, `from`
##   (the place and the name); not recorded is `-`, and an activity with no positions says `no GPS`.
## * **Where an activity went** (`route_cell`): one row for each visit to a cell of the grid in `geo/cells.nim` (a run
##   of consecutive samples in one cell, with its first and last time), so that questions about places are joins on
##   integers; `visits.nim` is the definition, written with the samples at import.
## * Deleting activities is `remove.nim`; `activities --delete` calls it.

import ../../../core/[extension, manifest]
import ../user/has
import ./[after, command, count, steps]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(userHasPoint, activityCount)]

const package* = Package(
  depends: @[
    "args", "bytes", "db", "fit", "geo", "hashing", "profiling", "ride", "time", "ui",
    "upkeep", "user", "warnings",
  ],
  fragments: @[
    # file, activity, ride_break, route, seen_file, route_cell (the cells of the grid
    # each activity went through)
    fragment("001-schema.sql")
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "put the activities of files (FIT) into the database",
      run: command.run,
      args: command.args,
      settings: true,
      head: command.headOptions,
    )
  ],
  defines: @[
    pointDecl(
      importStepPoint,
      ptkPipeline,
      summary =
        "what packages add to the reading of each file (the readings, the tags), without the importer knowing them",
    ),
    pointDecl(
      afterImportPoint,
      ptkPipeline,
      summary =
        "what packages do with the activities an import has just made, if any (the selection, the climbs selection)",
    ),
  ],
  contributes: contributions,
)

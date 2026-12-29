## The activities: listing them, choosing the selection, retiring and deleting.
##
## `nch activities` with no arguments shows the selection; with criteria (or `--all`), what is listed is found in the
## steps the usage numbers (`nch activities -h`: written once, there).  **The selection's style (`select`) marks the
## activities listed that are in the selection after the command.**  `--all` means everything, not just the selection.
## Nothing is deleted without an answer yes (`core/ask`: the question says what would be deleted; `-y` answers it).
## Criteria belong to this command alone; the other views (`climbs`, `map`, `calendar`) take the selection.  A retired
## activity (`--retire`) is kept, so that its file is not imported again, but is out of sight everywhere
## (`importer/retired.nim`: the view `activity` leaves it out); the searches here read `activity_all` with `--retired`
## saying which, and a selection never holds one.
##
## * **A request** (`request.nim`): what the command line asks, as a value that cannot say what means nothing: an action
##   (list, delete, retire, unretire) on a scope (the selection, every activity, those that match filters, with an
##   optional limit: the first or last N of the order).  A `Filter` is a criterion as typed (it may refer to `latest` or
##   `previous`); resolving it (`command.nim`) gives a `Resolved` one.
## * **Criteria** (`criteria.nim`): the command line parsed into a `Request`, and the `Resolved` filters turned into SQL
##   in one place (`matchSql()`, which takes no reference), used to list, count and save.  `latest` and `previous` refer
##   to an activity (the newest of those that meet the other criteria; the one that was selected before).  `--invert`
##   negates all of them taken together.
## * **The point `activities/criteria`**: a package may offer an option that picks activities (a `Criterion`: the
##   option's description, and `resolve()`, which gives an SQL condition on the activity `a` and its file `f`).
##   `climbs` offers `--climbs`.  The offered options appear in `--help` and are parsed like the others; the SQL pieces
##   carry the package that wrote them, so this package may run a condition that reads tables it does not.
## * **A subject** (`subject.nim`): contributes the activities to `subject/subjects`, as the default, with how many the
##   user's selection holds.
## * **Map frames** (`mapframes.nim`): the routes of the selected activities and the heat (how often each place was
##   visited), offered to `map/frames` with the style of each.
## * **Lines of the map's plots** (`maplines.nim`): the readings of each selected activity, and the time since its
##   start, along its distance, offered to `map/lines`.
## * **A calendar frame** (`calendarframe.nim`): the days of the selected activities and the line that sums them up,
##   offered to `calendar/frames`.
## * **The inside of an activity** (`activityframes.nim`): a second subject, `activity`, whose things are the selected
##   activities one by one, with where a line over its time breaks (its gaps: the breaks over time), and its frames on
##   the axis of one activity: each reading the device recorded (`series`), and the breaks.  Other packages present what
##   they know of activities themselves: `altitude` the altitude, `ff` the impulse (a frame of the plot, a shade of the
##   calendar).
## * **A section of the summary** (`summarysection.nim`): the ride (its times, speed, the rider's totals of the values
##   in a ride, `Value.inRide`: its distance, elapsed time and ascent, up to it and their places among the rider's
##   rides, with medals, by `ranks`, in one table, and its tags, each opening its page), offered to `summary/sections`;
##   and the rides with a tag, the section of a tag's page (`tagsection.nim`, the tags being a subject of the `tags`
##   package); the subject's things one by one (`subject.activityPicking`: the selected in the selection's order, or
##   all) serve the summary and the plot.
## * **Its values** (`activityvalues.nim`): the distance, the active time, the elapsed time, the average speed while
##   active and the greatest speed (the best average over 10 s of the speed readings without their spikes, the SQL
##   function `max_speed_kmh`), offered to `subject/values`; with those of other packages they make the range options
##   (`--distance 40km..`), the keys of `--sort`, the columns of the table (those shown unless told otherwise, and those
##   the command line used) and its totals.
## * The table (`table.nim`) and its rows (`rows.nim`): as a value used has a column, so has a filter by text that is
##   not the name: the tags `--tags` matched, the path `--paths` found (all the tags, and the path, with `-v`); the
##   delete (`deleterun.nim`).
## * **The selection's order** is what was listed when it was chosen (`--sort KEY... --select`), kept as each activity's
##   place in it (`selection`), not as the keys: nothing is worked out again when it is read.  Plain `nch activities`
##   lists it in that order with the columns always shown.  Contributes to `importer/after` (`imported.nim`): after an
##   import the new activities become the selection, the newest first (if there are none, it stays).
## * **The small map of a ride** (`mapinset.nim`, to `summary/insets`; drawn by `smallmap`): its route over its page, on
##   the roads ridden there, the part that the cursor's row is about bright.

import ../../../core/[extension, manifest]
import ../../spine/importer/after
import
  ./[
    activityframes, activityvalues, calendarframe, command, criterion, imported,
    landmarkrides, mapframes, mapinset, maplines, subject, summarysection, tagsection,
  ]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    subject.contribution(),
    calendarframe.contribution(),
    calendarframe.days(),
    summarysection.contribution(),
    tagsection.contribution(),
    landmarkrides.contribution(),
    mapinset.contribution(),
    contribute(afterImportPoint, selectNewActivities),
  ] & mapframes.contributions() & maplines.contributions() &
    activityframes.contributions() & activityvalues.contributions()

const package* = Package(
  depends: @[
    "args", "cache", "calendar", "db", "fold", "geo", "groups", "importer", "lookup",
    "map", "names", "near", "plot", "ranks", "readings", "ride", "selection", "series",
    "smallmap", "subject", "summary", "tags", "time", "ui", "upkeep", "user",
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "the activities: show them, choose the ones other commands use",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  contributes: contributions,
  defines: @[
    pointDecl(
      activityCriterionPoint,
      ptkReachUp,
      summary =
        "options that pick activities, offered to `nch activities` (`--climbs`): a description and what it means as SQL",
    )
  ],
)

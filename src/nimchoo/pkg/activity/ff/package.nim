## Fitness and fatigue: the models, their impulses, the models selection and its curves.
##
## * **A model** (`calc.Model`) is a named set of the variables of the training impulse (gamma, zero, one), of the
##   fitness and fatigue curves (their decay times and their scales in form), and of which activities count (tag
##   patterns: an activity counts if it has a tag matching each; none, all of them).  Models belong to no user.  The
##   program makes one, `default` (the original's, `calc.defaultModel`), and otherwise it is like the others (edited,
##   deleted; a rebuild makes it again).
## * **`nch ff`** manages them as an editable type (`editable`; the declaration is `params.modelKind`): `--add NAME`
##   copies `--base NAME` and then the values given (with no `--base`, every value is given), `--edit NAME` changes
##   values or the name, `--delete` deletes what is listed.  A model's name is written and matched as a tag is (`tags`),
##   but is not one.
## * **The models selection** (`model_selection`) is a subject's, called `ff` in the views (`subject.nim`; the steps of
##   `subject/steps`, `--names` its criteria): `nch plot ff` draws the fitness, fatigue and form of each selected model
##   (`plotframes.nim`; the curves are `curve.nim`, their latest values `stats.nim`), and `nch calendar --shade fitness`
##   (or fatigue, form) shades the days by the first selected model's (`calendarshades.nim`).  For the activities' views
##   it offers the impulse of the selected activities, by the first selected model (`selectedimpulse.nim`): a frame of
##   `nch plot activities`, a bar a day, and the shade `nch calendar --shade impulse`; and a section of the summary of
##   an activity, `ff` (`summarysection.nim`): the ride's impulse, and every model's curves after it; and another,
##   `zones` (`zonesection.nim`): the time its heart rate spent in each of the user's zones, worked out when shown.  Its
##   values of the activities (`heartvalues.nim`): the average and the highest heart rate, and the impulse (the first
##   selected model's).  A new user starts with `default` selected (the point `user/made`; made again then if it was
##   deleted).
## * **The impulses**: an activity's is worked out from its heart rate with a model and the user's FTHR, one lump for
##   each stretch of riding (the importer's `readStretches`), at its centre (`calc` is the arithmetic, pure; `impulses`
##   stores them in `impulse`), with the user's FTHR and heart-rate zones (`user`).  They are worked out by the task
##   `impulses` (`kept.nim`, the point `upkeep/tasks`): after an import, and before a view whose frames need them; they
##   are deleted when the FTHR or the zones they were worked out with change (triggers of `user_profile` and
##   `user_zone`) or an edit changes what the model makes of the heart rate, so they are worked out again.  The patterns
##   choose which impulses count (`impulses.userLumps`), so changing them changes no impulse.  The faults of the sensor
##   are ignored (`readings/believed`: a stretch of half an hour that does not change, a spike far from the median of
##   the readings near it; a correction of faulty data, so not a setting; the heart rate stored is never changed); and
##   so is the time the ride was not active (the importer's breaks, as `stretch.timeBreaks`) and any between readings
##   more than `calc.maxGapS` apart (`calc.runsOf`).
## * **The time in each zone is counted as the device does**: the limits are whole beats, rounded down, and a heart rate
##   at a limit is in the zone above it (`zones.limits`), so that with the same FTHR and zones the time in each is a
##   Garmin's to a minute or so.
##
## The tables (`ff_model`, `ff_model_pattern`, `model_selection`, `impulse`) are this package's.

import ../../../core/[extension, manifest]
import ../../spine/user/made
import ../../registry/upkeep/upkeep
import
  ./[
    calendarshades, command, heartvalues, kept, models, plotframes, selectedimpulse,
    subject, summarysection, zonesection,
  ]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    subject.contribution(),
    contribute(upkeepPoint, impulsesTask),
    contribute(userMadePoint, UserMade(setUp: selectForNewUser)),
  ] & plotframes.contributions() & calendarshades.contributions() &
    selectedimpulse.contributions() &
    @[
      # (the zones first, next to the other sections whose rows are about parts of the ride)
      zonesection.contribution(),
      summarysection.contribution(),
    ] & heartvalues.contributions()

const package* = Package(
  depends: @[
    "args", "calendar", "db", "readings", "ride", "series", "editable", "time", "fold",
    "hashing", "importer", "plot", "selection", "subject", "summary", "tags", "ui",
    "upkeep", "user",
  ],
  fragments: @[
    fragment("001-schema.sql").withSeed(seedDefaultModel, seedVersion)
      # ff_model (with `default`), ff_model_pattern, model_selection, impulse
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "the models of fitness and fatigue: list, add, edit, delete, choose",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  contributes: contributions,
)

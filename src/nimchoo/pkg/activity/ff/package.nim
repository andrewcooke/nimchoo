## Fitness and fatigue: a user's impulses, what they give for each ride, and the models made from them.
##
## * **An impulse** (`calc.Impulse`) is a named way to work out how much a ride trained its rider from its heart rate
##   (gamma, zero, one).  **A model** (`curve.Model`) is a curve: one of the impulses, averaged over the days with one
##   decay time, over the activities that count (tag patterns: an activity counts if it has a tag matching each; none,
##   all of them).  Any number of models use an impulse, and go with it.  Both belong to a user, who starts with the
##   impulse `default` and the models `fitness` and `fatigue` (`startingImpulse`, `startingModels`; the point
##   `user/made`), which are then like any other.
## * **`nch impulses` and `nch ff`** manage them as editable types (`editable`; `params.kindOf`): `--add NAME` copies
##   `--base NAME` and then the values given (with no `--base`, every value is given), `--edit NAME` changes values or
##   the name, `--delete` deletes what is listed.  The two commands are the same code (`command`), for either type.  A
##   name is written and matched as a tag is (`tags`), but is not one.  What is given is kept for the next database
##   (`keep`).
## * **The selections** follow the steps of `subject/steps`, `--names` their criteria.  The first selected impulse, by
##   name, is the one that a ride's impulse is shown by: the value `impulse` of the activities (`heartvalues.nim`) and
##   `nch calendar --shade impulse` (`selectedimpulse.nim`).  The models selection is a subject's, called `ff` in the
##   views (`subject.nim`).  The calendar's shades `fitness`, `fatigue` and `form` are of the models with those names
##   (`calendarshades.nim`).
## * It offers two sections of the summary of an activity: `ff` (`summarysection.nim`), the ride's impulse, and every
##   model after it; and `zones` (`zonesection.nim`), the time its heart rate spent in each of the user's zones, worked
##   out when shown.
## * **What an impulse gives**: one lump for each stretch of riding (the importer's `readStretches`), at its centre
##   (`calc` is the arithmetic, pure; `impulses` stores them in `impulse_lump`), with the user's FTHR and heart-rate
##   zones (`user`).  No decay is in it, so models with different decay times share the lumps.  They are worked out by
##   the task `impulses` (`kept.nim`, the point `upkeep/tasks`), for every impulse of the user: after an import, and
##   before a view that needs them; they are deleted when the FTHR or the zones change (triggers of `user_profile` and
##   `user_zone`) or a value of the impulse does, so they are worked out again.  The faults of the sensor
##   are ignored (`readings/believed`: a stretch of half an hour that does not change, a spike far from the median of
##   the readings near it; a correction of faulty data, so not a setting; the heart rate stored is never changed); and
##   so is the time the ride was not active (the importer's breaks, as `stretch.timeBreaks`) and any between readings
##   more than `calc.maxGapS` apart (`calc.runsOf`).
## * **The time in each zone is counted as the device does**: the limits are whole beats, rounded down, and a heart rate
##   at a limit is in the zone above it (`zones.limits`), so that with the same FTHR and zones the time in each is a
##   Garmin's to a minute or so.
##
## The tables (`impulse`, `impulse_lump`, `ff_model`, `ff_model_pattern`) are this package's.

import ../../../core/[extension, manifest]
import ../../spine/user/made
import ../../registry/upkeep/upkeep
import
  ./[
    calc, calendarshades, command, curve, heartvalues, keep, kept, models,
    selectedimpulse, subject, summarysection, zonesection,
  ]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    subject.contribution(),
    contribute(upkeepPoint, impulsesTask),
    contribute(userMadePoint, UserMade(setUp: startUser)),
  ] & calendarshades.contributions() & selectedimpulse.contributions() &
    @[
      # (the zones first, next to the other sections whose rows are about parts of the ride)
      zonesection.contribution(),
      summarysection.contribution(),
    ] & heartvalues.contributions()

const package* = Package(
  depends: @[
    "args", "calendar", "db", "readings", "ride", "series", "editable", "time", "fold",
    "importer", "selection", "subject", "summary", "tags", "ui", "upkeep", "user",
  ],
  fragments: @[fragment("001-schema.sql")],
    # impulse, impulse_lump, ff_model, ff_model_pattern
  commands: @[
    CommandDecl(
      name: commandOf(Model),
      summary: "the models of fitness and fatigue: list, add, edit, delete, choose",
      run: runOf[Model],
      args: argsOf[Model],
      head: headOptions,
    ),
    CommandDecl(
      name: commandOf(Impulse),
      summary:
        "how a ride's training impulse is worked out: list, add, edit, delete, choose",
      run: runOf[Impulse],
      args: argsOf[Impulse],
      head: headOptions,
    ),
  ],
  contributes: contributions,
)

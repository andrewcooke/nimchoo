## Names for places: GeoNames features, and the author's own landmarks.
##
## Climbs and activities are named from places near them.  The names come from GeoNames files downloaded on demand and read by
## one-degree cells into `feature` and `coverage`; every feature is kept and the rules choose.  A name is decided in the run
## that needs it, or the command stops with the reason (`DownloadError`); `--no-network` uses what is in the table and
## the cache and never fetches: what would need the network is an `OfflineError` (a kind of `DownloadError`), so the
## name stays null and a later run that may use the network makes it (never a stored ""; the callers count the ones left
## and say so, without an error, because tests and the author use `--no-network` on purpose).  Do not build lazy back-filling
## for a bad connection: the program needs the internet for names and says so.  This package owns `country`, `country_cell`, `country_cell_done`, `coverage`, `feature` and `landmark`.
##
## **Landmarks** (`nch landmarks`) are the author's own names for places, shared by all users, and come before every other
## name: a ride that turns round inside a landmark's circle is "<landmark> and back", a climb that tops out in it is called by
## it.  Suggestions are found from the features and the rides.  `return`, given for a position (`--near return`, `--add
## NAME --at return`), is where the user's one selected ride turned round: it needs the activities, which are above this
## package, so it defines the point `names/rides` (`rides.nim`), which `activities` contributes.  A landmark is an editable
## type (`params.landmarkKind`, `editable`: `--edit NAME`, `--names PATTERN... --delete`).  A landmark made, changed or
## deleted takes the names made from what is in its circle (as it was and as it is) with it (every user's), and they are made again straight away: the
## point `names/landmarks` (`changes.nim`), to which this package gives the rides' and `climbs` the climbs'.
##
## **The names of the rides are the program's**: the task `ride-names` (`kept.nim`, the point `upkeep/tasks`) names every
## activity that has none (`naming.nim`), run by an import and by `nch landmarks` when a landmark changes; the importer
## writes the name, as `activity` is its table (`importer/named.nim`).
##
## **The time zone of a ride** is found when it is named: the zone GeoNames gives most of the places nearest its start
## (`activity.zoneOf`), and the offset of that zone's clock when it started, from the IANA rules the system keeps
## (`zoneinfo`).  It is what the ride's own clock read, which `nch activities --starts` compares with the computer's.  The
## zone the file gives (its device's clock less UTC) is checked against it to the quarter hour (a device can be seconds
## out, or have been set to the wrong zone: an advisory), and is used where the other cannot be had (no zone near the
## start, or no rules for it: a warning).

import ../../../core/[extension, manifest]
import ../../registry/upkeep/upkeep
import ./[changes, command, kept, rides]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(upkeepPoint, rideNamesTask),
    contribute(landmarkChangePoint, rideNamesChange),
  ]

const package* = Package(
  depends: @[
    "args", "db", "download", "editable", "fold", "geo", "importer", "near",
    "profiling", "series", "ui", "upkeep", "user", "zip", "zoneinfo",
  ],
  fragments: @[
    fragment("001-schema.sql"),
    fragment("002-zone.sql"),
      # country, coverage, feature, country_cell, country_cell_done, landmark (the author's own names for places)
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "places of your own, named: they come before every other name",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  defines: @[
    pointDecl(
      landmarkRidesPoint,
      ptkReachUp,
      summary =
        "what `nch landmarks` needs of the activities above it: the point of return of the selected ride",
    ),
    pointDecl(
      landmarkChangePoint,
      ptkVariant,
      summary =
        "what a landmark made or deleted changes: each package that names things from the landmarks forgets the names in its circle, and says the task that makes them again",
    ),
  ],
  contributes: contributions,
)

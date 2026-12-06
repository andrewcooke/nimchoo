## A ride as any reader gives it, and the activities made of it: the timer, the breaks, the positions.
##
## The vocabulary between a format's reader and the importer, so that neither speaks in the other's terms.  A reader (FIT's
## is `fit/activity.nim`) decodes a file into a `Recording` (`recording.nim`): what the file says, unsorted and uncleaned:
## the sessions' times and sport, the positions as fixes, the samples of each reading, the timer's events.  `finish`
## (`finish.nim`) makes the activities of it (`ActivityData`, `activity.nim`), by rules written once for every format:
## time order and the last of a second, records to their sessions, the positions cleaned (`clean.nim`), the timer's
## segments, the breaks between them (`stretch.nim`), a session cut at a break of more than 12 hours, the ground covered.
## The sport is text in the program's words, which a reader translates where it knows them and passes through where it
## does not; `sport.nim` names those the program has rules about.  Pure: no database, no files.

import ../../../core/manifest

const package* = Package(
  depends: @["geo", "profiling", "readings", "time", "ui", "warnings"], fragments: @[]
)

## The selection: the activities that commands work on unless told otherwise.
##
## It is what `map`, `calendar`, `tags` and the like use (the climbs and the segments have selections of their own,
## `sectors`).
##
## * **The selection** is a scratchpad in the database (table `activity_selection`).  It belongs to one user; it is
##   replaced whenever `activities --select` is given (by what is listed: with `--also` the selection is added to it,
##   with `--within` only the selection was searched) or an import adds activities.  A view shows the selection as it is
##   when the view is made.
## * **Its order** is kept in it: each activity's place, as it was listed when it was chosen.  Nothing is worked out
##   again when it is read, so a change to what the order was made from (a climb renamed, a figure worked out again)
##   cannot break it; it is a snapshot, as the selection is.

import ../../../core/manifest

const package* = Package(
  depends: @["db", "importer", "user"],
  fragments: @[
    fragment("001-schema.sql") # selection
  ],
)

## A subject's selected things one at a time, in the terminal, with what the packages say of each.
##
## `nch summary [SUBJECT]` shows the things of the selection in its order (as it was listed when chosen: `activities
## --sort ... --select`), one at a time, in the window (`ui/pager`): a title (the thing as its subject says it), then its
## sections in the order the packages are built (the more fundamental first: the ride before its efforts), spaced alike
## and their tables unlined, at their natural width (`layout`).  The keys scroll the window, and `n` and `p` page
## through the selection.  Enter on a thing a table names (a climb in a ride's efforts) shows its summary over this
## one, among the selection of its kind if its section shows the selected (`-`), among all if it shows all (`=`): what
## `nch summary climbs` or `nch summary climbs --all` shows, the selection unchanged; a headline's item may open
## one too (a ride's tag opens the tag's page, among all the tags: `nch summary tags --all`, its rides); and Esc goes back.  `--all`
## pages through every thing of the subject, in its own order, and `--sort` orders the things by the subject's keys
## (those of `nch climbs --sort`; `--reverse` the other way round).  `nch --no-window`, and output that is
## not a terminal, print every thing whole.
##
## The summary is a view and knows no subject: it defines the point `summary/sections` (`sections.nim`), to which the
## packages that know a subject contribute what they show of one of its things (`activities`: the ride; `sectors`: its
## efforts; `climbs` and `segments`: the efforts on one), and reads the subjects from `subject/subjects` (a subject
## gives its things one by one: its selection, or all).  A section reads once a thing and gives its block
## (`blocks`: text, and tables, a `tabular.Grid`, a table with the things its rows show); what is shown is the section's,
## how and where the view's.

import ../../../core/[extension, manifest]
import ./[command, sections]

const package* = Package(
  depends: @["args", "db", "subject", "ui", "upkeep", "user"],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "a subject's selected things (by default the activities) one at a time",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  defines: @[
    pointDecl(
      summarySectionPoint,
      ptkPresentation,
      summary =
        "the sections of a summary, contributed by the packages that know a subject: what they show of one of its things, as lines in the markup",
    )
  ],
)

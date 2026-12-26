## A subject's things one at a time, with what the packages say of each: what `nch` alone shows.
##
## `nch` shows the activities of the selection in its order (as it was listed when chosen: `activities --sort ...
## --select`), one at a time, in the window (`ui/pager`): a title (the thing as its subject says it), then its sections
## in the order the packages are built (the more fundamental first: the ride before its efforts), spaced alike and their
## tables unlined, at their natural width (`layout`).  The keys scroll the window, and `n` and `p` page through the
## selection.  Enter on a thing a table names (a climb in a ride's efforts) shows its summary over this one, among the
## selection of its kind if its section shows the selected (`-`), among all if it shows all (`=`), the selection
## unchanged; a headline's item may open one too (a ride's tag opens the tag's page, among all the tags, its rides); and
## Esc goes back.  Under the first summary is the page of the subjects: of each with a summary, a section of its things,
## folded: a table, the name first (which opens it), then the figures its other displays give, sorted by its headings
## (`Picking.table`), the selected in the selection's colour.  Esc on the first summary goes to it, opened on the row of
## the thing left (so that Enter goes back), and Esc there leaves; with nothing selected the window opens on it.  `nch
## --no-window`, and output that is not a terminal, print every selected activity whole.
##
## The summary is a view and knows no subject: it defines the point `summary/sections` (`sections.nim`), to which the
## packages that know a subject contribute what they show of one of its things (`activities`: the ride; `sectors`: its
## efforts; `climbs` and `segments`: the efforts on one), and reads the subjects from `subject/subjects` (a subject
## gives its things one by one: its selection, or all).  A section reads once a thing and gives its block (`blocks`:
## text, and tables, a `tabular.Grid`, a table with the things its rows show); what is shown is the section's, how and
## where the view's.  A package may also offer a picture of a thing (`summary/insets`: a small map), which a key shows
## in a box over the page and hides again, on or off for every page.  A page whose own thing has none (a tag's, the
## subjects') shows that of the thing the cursor's row names: the map of the ride; the box is empty with the cursor on a
## row that names none.

import std/options
import ../../../core/[extension, manifest]
import ./[command, sections]

const package* = Package(
  depends: @["args", "db", "lookup", "subject", "ui", "upkeep", "user"],
  alone: some(
    AloneDecl(
      run: command.run,
      intro: command.intro,
      tables: @[
        ("the keys of the window", command.keyTable),
        ("the sections of the summary", command.sectionTable),
      ],
    )
  ),
  defines: @[
    pointDecl(
      summarySectionPoint,
      ptkPresentation,
      summary =
        "the sections of a summary, contributed by the packages that know a subject: what they show of one of its things, as lines in the markup",
    ),
    pointDecl(
      summaryInsetPoint,
      ptkPresentation,
      summary =
        "the pictures shown over a summary's page and hidden again by a key (`m`: a small map), contributed by the packages that know a subject",
    ),
  ],
)

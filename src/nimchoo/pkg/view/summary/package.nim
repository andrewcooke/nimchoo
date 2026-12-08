## A subject's selected things one at a time, in the terminal, with what the packages say of each.
##
## `nch summary [SUBJECT]` shows the things of the selection in its kept order (`activities --sort ... --select`), one at a
## time: a title (the thing as its subject says it), then what the window has room for of its sections (their headlines
## first, then plain text, the selected rows of tables, asides, and the other rows, each round the sections: `layout`), in the order the packages are built (the more fundamental first: the ride before its efforts).  The keys move through the selection (right,
## space or Enter, left; `q`), and the page is laid out again when the window is resized.  `--full`, and output that is not
## a terminal, print every section in full for every thing.
##
## The summary is a view and knows no subject: it defines the point `summary/sections` (`sections.nim`), to which the
## packages that know a subject contribute what they show of one of its things (`activities`: the ride; `segments`: its
## efforts), and reads the subjects from `subject/subjects`.  A section reads once a thing and gives a block of lines in the markup, ranked by their styles
## (`blocks`), in one or more forms, widest first (the view shows the first that fits the window: `layout.chosen`);
## what is shown is the section's, which form, how and where the view's (dev/summary.md, part F).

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
        "the sections of a summary, contributed by the packages that know a subject: what they show of one of its things, as lines ranked by their styles",
    )
  ],
)

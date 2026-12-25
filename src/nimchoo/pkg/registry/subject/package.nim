## Subjects: what the views are views of (the activities, the climbs).
##
## Also the steps of a search that involve a subject's selection (`steps.nim`): the options `--all`, `--select`, `--also` and
## `--within`, the rules between them and the usage's numbered list of them, written once for every subject's command;
## the keys that show one thing in another view (`subject/keys`: the summary's window offers them, a view contributes its own);
## `--sort KEY...` (`sort.nim`: the keys each subject offers, the better first, and the order as SQL); the values of a
## subject's things (`values.nim`: a figure declared once by the package that knows it, from which the
## command that lists makes a range option, a key of `--sort`, a column and a total);
## and what every view does with the subjects and their frames (`views.nim`: choosing them, the usage's table, the stop
## when the selection is empty).

import ../../../core/[extension, manifest]
import ./[subjects, values]

const package* = Package(
  depends: @["args", "db", "ui", "user"],
  defines: @[
    pointDecl(
      subjectPoint,
      ptkVariant,
      summary =
        "the subjects a view can show (activities, ...): a name, a summary, whether it is the default, and how many its selection holds",
    ),
    pointDecl(
      thingKeyPoint,
      ptkPresentation,
      summary =
        "the keys that show the thing in the window in another view (`M`: a map of it), contributed by the views",
    ),
    pointDecl(
      valuePoint,
      ptkVariant,
      summary =
        "the values of a subject's things (an activity's distance): each a range option, a sort key, a column and a total of the command that lists them",
    ),
  ],
)

import std/[sequtils, strutils, unittest]
import nimchoo/core/[extension, globals, line, markup]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/registry/subject/[subjects, views]
import nimchoo/pkg/view/calendar/command as calendarCommand
import nimchoo/pkg/view/calendar/frames as calendarFrames
import nimchoo/pkg/view/map/lines
from nimchoo/registry import extensions
import ../../support/[rooms, styles]

type Toy = object ## a frame of no view: what the helpers need, and nothing else
  subject: string
  summary: Line

let toys = @[
  Toy(subject: "a", summary: ~"the x"),
  Toy(subject: "a", summary: ~"the y"),
  Toy(subject: "b", summary: ~"the z"),
]

suite "subject: what a view does with its frames":
  test "those of a subject, in order; none is a problem that says so":
    check framesFor(toys, "a", "a toy").params.mapIt(it.summary.text) ==
      @["the x", "the y"]
    check framesFor(toys, "c", "a toy").problem.contains(
      "no frame of c can be shown on a toy"
    )
  test "the table: a row a frame, under its subject, and the default":
    let subjects = @[Subject(name: "a"), Subject(name: "b")]
    let t = frameTable(subjects, toys, 80, "a").mapIt(it.text)
    for s in ["the x", "the y", "the z"]:
      check t.anyIt(s in it)
    check t[^1].contains("the subject is a when none is given")

suite "views: the real ones":
  test "a view's help draws its table as the help's tables are: indented, with lines between the columns":
    let g = Globals(extensions: extensions)
    let rows = calendarCommand.usageText(g, room(120)).texts.filterIt("│" in it)
    check rows.len > 0 and rows.allIt(it.startsWith("  "))

  test "each view's default subject is one it can show":
    check framesOf(extensions.get(calendarFramePoint), calendarCommand.defaultSubject).len ==
      1
    for default in [mappedSubject, calendarCommand.defaultSubject]:
      check extensions.get(subjectPoint).anyIt(it.name == default)

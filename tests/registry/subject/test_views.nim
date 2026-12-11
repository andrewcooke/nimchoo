import std/[sequtils, strutils, unittest]
import nimchoo/core/[extension, globals, line, markup]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/registry/subject/[subjects, views]
import nimchoo/pkg/view/calendar/command as calendarCommand
import nimchoo/pkg/view/calendar/frames as calendarFrames
import nimchoo/pkg/view/map/command as mapCommand
import nimchoo/pkg/view/map/frames as mapFrames
import nimchoo/pkg/view/plot/command as plotCommand
import nimchoo/pkg/view/plot/frames as plotFrames
import nimchoo/pkg/view/summary/command as summaryCommand
from nimchoo/registry import extensions
import ../../support/[rooms, styles]

type Toy = object ## a frame of no view: what the helpers need, and nothing else
  subject, name: string
  summary: Line
  shown: bool

let toys = @[
  Toy(subject: "a", name: "x", summary: ~"the x", shown: true),
  Toy(subject: "a", name: "y", summary: ~"the y", shown: false),
  Toy(subject: "b", name: "z", summary: ~"the z", shown: false),
]

suite "subject: what every view does with its frames":
  test "no frames asked for: those shown, else all of them":
    check chooseFrames(toys, "a", @[], "a toy").params.mapIt(it.name) == @["x"]
    check chooseFrames(toys, "b", @[], "a toy").params.mapIt(it.name) == @["z"]
  test "those asked for, in that order, each once; one that is not there says what are":
    check chooseFrames(toys, "a", @["y", "x", "y"], "a toy").params.mapIt(it.name) ==
      @["y", "x"]
    check chooseFrames(toys, "a", @["z"], "a toy").problem.contains(
      "'z' is not a frame of a (the frames are x, y)"
    )
    check chooseFrames(toys, "c", @[], "a toy").problem.contains(
      "no frame of c can be shown on a toy"
    )
  test "the table: a row a frame under its subject, the shown marked, and what the marks mean":
    let subjects = @[Subject(name: "a"), Subject(name: "b")]
    let t = frameTable(subjects, toys, 80, "a").mapIt(it.text)
    check t.anyIt("x*" in it and "the x" in it) and t.anyIt(
      "y " in it and "the y" in it
    )
    check t[^1].contains("the subject is a when none is given")

suite "views: the real ones":
  test "each view's help draws its table as the help's tables are: indented, with lines between the columns":
    let g = Globals(extensions: extensions)
    for usage in [
      calendarCommand.usageText(g, room(120)),
      mapCommand.usageText(g, room(120)),
      plotCommand.usageText(g, room(120)),
      summaryCommand.usageText(g, room(120)),
    ]:
      let rows = usage.texts.filterIt("│" in it)
      check rows.len > 0 and rows.allIt(it.startsWith("  "))

  test "each view's default subject is one it can show (the plot: one activity; the map and the calendar: the activities)":
    check plotCommand.defaultSubject == "activity"
    check chooseFrames(
      extensions.get(plotFramePoint), plotCommand.defaultSubject, @[], "a plot"
    ).kind == pkOk
    check chooseFrames(
      extensions.get(mapFramePoint), mapCommand.defaultSubject, @[], "a map"
    ).kind == pkOk
    check framesOf(extensions.get(calendarFramePoint), calendarCommand.defaultSubject).len ==
      1
    for default in [
      plotCommand.defaultSubject, mapCommand.defaultSubject,
      calendarCommand.defaultSubject,
    ]:
      check extensions.get(subjectPoint).anyIt(it.name == default)

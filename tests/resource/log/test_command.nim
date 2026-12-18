import std/[options, os, sequtils, strutils, unittest]
import nimchoo/core/[globals, line, logfile, optdoc, theme]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/ui/[laidout, style, vocabulary]
import nimchoo/pkg/resource/log/[lines, params]
import nimchoo/pkg/resource/log/command as logCommand
import ../../support/rooms

let colour = Paint(theme: parseTheme("bad fg=red weight=bold"), painting: pnColour)

let dir = getTempDir() / "nch-test-log-command"
let commands = @["activities", "map", "climbs", "fit"]

proc logWith(name: string, lines: varargs[string]): string =
  removeDir(dir / name)
  createDir(dir / name)
  result = dir / name / "nch.log"
  writeFile(result, lines.join("\n") & "\n")

const
  run1 = "2026-11-02T10:00:00Z INFO  activities run        /a"
  fail1 =
    "2026-11-02T10:00:01Z ERROR activities failed     /a/bad.fit  (bad format) why"
  run2 = "2026-11-02T11:00:00Z INFO  activities run        /b"
  dup2 =
    "2026-11-02T11:00:01Z INFO  activities duplicate  /b/x.fit  same content as /b/y.fit"

suite "nch log: the command line":
  test "commands and events are told apart":
    let p = parseArgs(
      @["activities", "failed", "map", "advisory", "--last", "-n", "5"], commands
    )
    check p.problem == ""
    check p.params.filter.commands == @["activities", "map"]
    check p.params.filter.events == {leFailed, leAdvisory}
    check p.params.filter.last and p.params.filter.count == some(5)
  test "no arguments: no filter":
    check parseArgs(@[], commands).params.filter == Filter()
  test "problems":
    check parseArgs(@["bogus"], commands).problem.contains(
      "neither a command nor an event"
    )
    check parseArgs(@["bogus"], commands).problem.contains("advisory")
      # the known names are listed
    check parseArgs(@["bogus"], commands).problem.contains("map")
    check parseArgs(@["-n"], commands).problem.contains("needs a value")
    check parseArgs(@["-n", "0"], commands).problem.contains("number of lines")
    check parseArgs(@["-n", "x"], commands).problem.contains("number of lines")
    check parseArgs(@["--bogus"], commands).problem.contains("unexpected option")
    check parseArgs(@["-h"], commands).help
  test "NAME is completed: the commands and the events":
    let offer = logSpec().argsDoc.positional.completion
    check offer.kind == ckDynamic
    check offer.provide(Globals(commandNames: commands), "a") ==
      @["activities", "advisory"]

suite "nch log: showing":
  test "the lines, plain without colour":
    let p = logWith("plain", run1, fail1, run2, dup2)
    check show(p, Filter(commands: @["activities"], last: true)).lines.mapIt(it.text) ==
      @[run2, dup2]
    check show(p, Filter(events: {leFailed})).lines.mapIt(it.text) == @[fail1]
  test "with colour the level word and the event word are coloured":
    let p = logWith("colour", fail1)
    let drawn = show(p, Filter()).lines.mapIt(render(it, colour))
    check drawn[0].contains("\e[1;31mfailed\e[0m")
    check drawn[0].startsWith("2026-11-02T10:00:01Z \e[1;31mERROR\e[0m activities ")
      # (the level too)
  test "no log yet":
    check show(dir / "nonesuch" / "nch.log", Filter()).problem.contains("no log")
  test "no run to show, and why it may be":
    let p = logWith("norun", "2026-11-01T15:58:42Z INFO  activities start: 3 files")
    let r = show(p, Filter(commands: @["activities"], last: true))
    check r.problem.contains("no run of activities")
    check r.problem.contains("not recognised")
    let q = logWith("norun2", run1)
    check not show(q, Filter(commands: @["heatmap"], last: true)).problem.contains(
      "not recognised"
    )

suite "nch log: in the window":
  test "the newest first, where the window opens; printed, the oldest first":
    let t = windowed(@[plain("old"), plain("new")], 40)
    check t.whole.mapIt(it.text) == @["new", "old"]

## `nch log`: show the log, filtered, with the events coloured as on the screen.
## The file itself stays plain text (an escape next to a word would stop
## `grep -w` matching).  Newer than the commands whose lines it reads, but it
## knows them only by name (the log's command column).

import std/[algorithm, options, os, sequtils, strutils]
import ../../../core/[globals, logfile]
import ../../library/args/[args, usage]
import ../../library/ui/[laidout, pager, style]
import ./[lines, params]

{.push raises: [].}

const commandName* = "log" ## what the user types after `nch`
const headOptions* = hoNone ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch log`, described (for tab completion).
  logSpec().argsDoc

const
  intro = @[
    ~"Show the log (see NCH_LOG).  Each NAME is a command or an event: a command (import, activities, climbs, cache ...) shows the lines of those commands, an event (failed, advisory, duplicate ...) shows those events; both together show the events of those commands.  Several of one kind mean \"any of them\".  With no names, everything."
  ]
  notes = @[
    ~"On a terminal the event words have the styles they have in `nch import` (imported good, failed bad, advisory a warning, duplicate dimmed: their colours are the theme's, see `nch --theme`)."
  ]

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction, the options and the notes, wrapped to the room.
  usageOf(commandName, headOptions, logSpec().argsDoc, room, intro, notes)

type Shown* = object ## What `nch log` shows: the lines, or what is wrong.
  case found*: bool
  of true:
    lines*: seq[Line]
  of false:
    problem*: string

proc show*(path: string, f: Filter): Shown =
  ## The lines to print for the log at `path` (the level and event words in their styles), or what is wrong.
  if not fileExists(path):
    return Shown(found: false, problem: "no log at " & path & " yet")
  var all: seq[LogLine]
  try:
    for l in lines(path):
      all.add parseLine(l)
  except IOError as e:
    return Shown(found: false, problem: "cannot read " & path & ": " & e.msg)
  let s = select(all, f)
  if s.noRun:
    return Shown(
      found: false,
      problem:
        "no run of " &
        (if f.commands.len > 0: f.commands.join(" or ")
        else: "any command") & " in the log" & (
          if all.anyIt(it.fields.isNone):
          " (lines from before the log's current format are not recognised)"
          else: ""
        ),
    )
  result = Shown(found: true)
  for l in s.lines:
    result.lines.add styled(l)

func windowed*(lines: seq[Line], room: Room): Laid =
  ## The log as the window shows it: the newest first, at its top, where the window opens (printed, the oldest first,
  ## as it is written).
  textOf(lines.reversed, room)

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch log ARGS`; returns the exit status.
  let parsed = parseArgs(args, g.commandNames)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch log", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch log", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  let path = envLogPath()
  if path.isNone:
    return failure(
      g,
      "nch log",
      ~"logging is switched off (NCH_LOG is empty, or there is no home directory)",
    )
  let r = show(path.get, p.filter)
  if not r.found:
    return failure(g, "nch log", r.problem)
  g.showText(
    r.lines,
    proc(room: Room): Laid =
      windowed(r.lines, room),
    none(Line),
  )
  exitOk

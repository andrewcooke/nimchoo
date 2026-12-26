## What every `nch` command shares: the options given before the command name, exit codes and how to report to the user.
##
## A command's `run(args): int` returns one of these.  It never raises an
## expected error (bad input, I/O trouble): it reports it on stderr, in one
## line and without a stack trace, and returns `exitFailure`.  Anything else
## that escapes is a bug and is left to crash with a trace.

import std/[options, strutils]
import ./[access, extension, fragment, line, logfile, markup, theme]
export logfile.Log, logfile.Level, logfile.LogEvent

{.push raises: [].}

type OutStream* = enum ## where a command's text goes
  osOut ## stdout: what was asked for
  osErr ## stderr: what is said about it (problems, progress, notes)

type WindowChoice* = enum
  ## whether a result that does not fit is shown in the window, as typed
  wcDefault
    ## neither said: as the command does by default (`nch` alone in the window, every command printed)
  wcWindow ## `--window`, `-w`
  wcNoWindow ## `--no-window`

type Repeating* = ref object
  ## A command of the script of settings being run (`db/given`): nobody sees what it says, unless it failed.
  said*: seq[Line]
  notThere*: int ## how many of the things it is about are not in the database (yet)

type Globals* = object ## Options given before the command name, for every command.
  dbPath*: Option[string]
    ## the database file (`--db`); none: the default (`store.dbPathAndSource`)
  user*: Option[string] ## whose data to work with (`--user`); none: the default user
  offline*: bool
    ## do not use the network (`--no-network`): the names service answers "nothing" everywhere
  window*: WindowChoice
    ## whether a result that does not fit is shown in the window (`--window`, `--no-window`)
  readOnly*: bool
    ## open the database read-only: nothing is created, nothing applied, nothing written (`openStore`, `openSession`); a
    ## database that is missing, or made by another version, is a `StoreError`.  For tab completion (`nch __complete`),
    ## which must change nothing.
  fragments*: seq[Fragment] ## the schema: the fragments of all modules
  leading*: seq[string]
    ## the arguments before the command's name (`--db PATH`, `--user NAME`, `--no-network`, `--window`, `--no-style`),
    ## as they were typed (`nch` fills it): what a corrected command line (`unitfix`) must keep, for it to run on the
    ## same database as the user
  commandNames*: seq[string]
    ## the names of all the commands (what `nch log` accepts as a filter)
  log*: Log ## the log file; nil (disabled) unless `nch` opened it
  access*: Access ## who may touch which table (`nch` fills it; nil: nothing is checked)
  extensions*: Extensions
    ## what the packages contribute to each other's extension points (`nch` fills it from the registry)
  theme*: Theme
    ## what the styles of text look like (`nch` chooses it: the `themes` package; empty: the terminal's own text)
  ties*: TieLog
    ## the ties of the theme met while drawing (`theme.Tie`), kept once each for `nch` to log when the command ends;
    ## nil: not kept.  Shared, and written by what draws (`show`, the live views): the one mutable thing in `Globals`
  repeating*: Repeating
    ## what a command of the script of settings says is kept here, not written; nil: this is no such command
  width*: array[OutStream, Option[int]]
    ## how wide text may be on each stream (`nch` fills it: `ui/live.helpWidth()`); none: not measured (a test), as a
    ## pipe (`textWidth`)
  terminal*: array[OutStream, bool]
    ## whether each stream is a terminal (`nch` fills it; in tests, neither is): what a width is measured against
  painting*: array[OutStream, Painting]
    ## how each stream is written (`nch` fills it: in colour on a terminal that is not dumb, with NO_COLOR not set; else
    ## plain, with the stand-ins; both as markup with `--no-style`; in tests, colour)

const pipedWidth* = 120
  ## the width of text that is not going to a terminal (a file or a pipe has none)

const
  exitOk* = 0
  exitFailure* = 1 ## the work failed (unusable input, I/O error)
  exitUsage* = 2 ## the command line was wrong

func textWidth*(g: Globals, o: OutStream): int =
  ## How wide help, a usage or a table may be on `o`: the terminal's (`g.width`, which `nch` fills), else `pipedWidth`.
  g.width[o].get(pipedWidth)

func room*(g: Globals, o: OutStream): Room =
  ## Where text is laid out on `o`: as wide as `textWidth`, with the stand-ins of its painting (what a table or wrapped
  ## text must measure: `line.drawnWidth`).
  room(g.textWidth(o), g.painting[o].drawing)

proc say*(f: File, text: string) {.raises: [].} =
  ## Write to a standard stream.  If even that fails there is nothing more
  ## that can be done about it.
  try:
    f.write text
  except IOError:
    discard

proc file(o: OutStream): File =
  case o
  of osOut: stdout
  of osErr: stderr

func paintOf*(g: Globals, o: OutStream): Paint =
  ## How lines are written on `o`: in the theme in force, painted as `o` is.
  Paint(theme: g.theme, painting: g.painting[o], ties: g.ties)

proc show*(g: Globals, o: OutStream, line: Line) =
  ## Write a styled line to `o`, drawn as `o` is, the rest of its row in the theme's background (`toEdge`).
  if not g.repeating.isNil:
    g.repeating.said.add line
    return
  let paint = paintOf(g, o)
  file(o).say paint.shown(line) & paint.toEdge & "\n"

proc notThere*(g: Globals, n: int) =
  ## Say that `n` of the things the command is about are not in the database, for the script of settings, which tells it
  ## apart from having nothing left to do.  (A person is told by what the command says.)
  if not g.repeating.isNil:
    g.repeating.notThere += n

proc prompt*(g: Globals, o: OutStream, line: Line) =
  ## Write a styled line to `o` with no end of line, for a question whose answer is typed after it.
  file(o).say paintOf(g, o).shown(line)
  try:
    file(o).flushFile
  except IOError:
    discard

proc showAll*(g: Globals, o: OutStream, lines: seq[Line]) =
  ## Write styled lines to `o` (a usage, a table), drawn as `o` is.
  for l in lines:
    g.show(o, l)

proc tell*(g: Globals, o: OutStream, line: Line) =
  ## Write a message to `o`, wrapped to its width (`textWidth`), drawn as `o` is.
  g.showAll(o, line.wrapped(g.room(o)))

func oneLine*(text: string): string =
  ## A message on one line: the lines of a message from below (an `OSError` has "Additional info: ..." on a line of its
  ## own) joined with "; ".
  var parts: seq[string]
  for l in text.splitLines:
    if l.strip.len > 0:
      parts.add l.strip
  parts.join("; ")

func oneLine*(line: Line): Line =
  ## A message on one line, as for a string: where a span's text has newlines (a value, a path), its lines are joined
  ## with "; ", blank ones left out.
  for sp in line:
    if '\n' in sp.text:
      result.add Span(text: oneLine(sp.text), styles: sp.styles)
    else:
      result.add sp

proc usageError*(
    g: Globals, command: string, usage: seq[Line], problem: Line
): int {.raises: [].} =
  ## Report a bad command line: the problem (in `bad`, on one line, its literal text with backticks), then the usage.
  g.tell(osErr, within(oneLine(~"{command}: " & problem), styleName"bad"))
  g.showAll(osErr, usage)
  exitUsage

proc usageError*(
    g: Globals, command: string, usage: seq[Line], problem: string
): int {.raises: [].} =
  ## As above, with the problem as text.
  usageError(g, command, usage, plain(problem))

func warnLine*(problem: Line): Line =
  ## A warning ("warning: ..."): something advisory, the work done all the same; all in `warn`, on one line.
  within(oneLine(~"warning: " & problem), styleName"warn")

func warnLine*(text: string): Line =
  ## As above, from text.
  warnLine(plain(text))

func doneLine*(what: Line): Line =
  ## The line that says what was done ("done: 11 of 1,113 activities"): plain, with what it counts in the style that
  ## says what it is (`select`, `good`, `bad`).
  ~"done: " & what

proc warn*(g: Globals, problem: Line) =
  ## Say a warning on stderr (`warnLine`), wrapped to the width.
  g.tell(osErr, warnLine(problem))

proc warn*(g: Globals, text: string) =
  ## As above, from text.
  g.warn plain(text)

proc done*(g: Globals, what: Line) =
  ## Say what was done on stdout (`doneLine`), wrapped to the width.
  g.tell(osOut, doneLine(what))

proc sayDeleted*(g: Globals, what: Line) =
  ## The line that says what was deleted ("done: deleted ..."), what was deleted in `bad`, so that it stands out.
  g.done(within(what, styleName"bad"))

proc sayDeleted*(g: Globals, text: string) =
  ## As above, from text.
  sayDeleted(g, plain(text))

proc failure*(g: Globals, command: string, problem: Line): int {.raises: [].} =
  ## Report that the work failed: one message, on one line (wrapped to the width), all in `bad`, its literal text with
  ## backticks.
  g.tell(osErr, within(oneLine(~"{command}: " & problem), styleName"bad"))
  exitFailure

proc failure*(g: Globals, command, problem: string): int {.raises: [].} =
  ## As above, with the problem as text.
  failure(g, command, plain(problem))

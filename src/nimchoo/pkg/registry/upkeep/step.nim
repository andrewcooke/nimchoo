## One step of work that follows a command (an upkeep, or what is done after an import), run the one way: the lines that
## follow it while it works (two live lines on a terminal, nothing otherwise, nothing left if it was quick), what it says
## it did (a line each, in the log, and on the screen or back to the caller), and its failure, which does not stop the
## steps after it.

import std/options
import ../../../core/[errors, globals, line, logfile, markup]
import ../../library/ui/[live, style, units]
import ../../spine/user/session

{.push raises: [].}

type
  ReportKind* = enum
    rkDone ## what it did: a line on the screen ("done: ..."), and in the log
    rkDetail
      ## more of what it did (why some was not done, how it was done): in the log only, so that what is on the screen
      ## says one thing a line
    rkWarning ## what it could not do, and why: a warning on the screen, and in the log
    rkAdvisory
      ## something noticed in what it did (a sensor's fault): in the log, and on the screen only counted, with how to see it

  StepReport* = object
    ## What a step says, as its kind says: on the screen a line of markup, plain with what it made, selected or dropped
    ## in the style that says so (`good`, `select`, `bad`); in the log, its text.
    kind*: ReportKind
    line*: Line

  Show* = proc(lines: seq[Line], final: bool) {.closure, raises: [].}
    ## How a step shows work that takes a while: the lines that follow it, as often as it likes (`runStep` decides how
    ## often they are drawn, and whether at all: only on a terminal); `final` is the last frame, which stays on the screen.
    ## Library code does not print, so this is how the lines are drawn for it.

  Say* = proc(line: Line) {.closure, raises: [].}
    ## A line for the screen (the downloads a step makes say theirs through it).

  StepContext* = object
    ## What a step is given besides the database: the settings of the run (the cache, `--no-network`, the log), the command
    ## it is run for, and the two ways to be seen.
    g*: Globals
    command*: string ## what the log calls the command it is run for: "import"
    show*: Show
    say*: Say

  Shown* = enum
    ## What a step shows on the screen (the log has what it says, whatever this is).
    shAll ## its live lines, what it says and its failure
    shFailures ## only its failure (`nch import -q`)
    shNothing ## nothing: the caller shows what came back (a view, whose page says it)

  Done* = object ## What steps said, and what they could not do.
    said*: seq[StepReport]
    failures*: seq[string] ## each what was not done, and why
    advisories*: int
      ## how many of what they said are advisories (in the log: the caller says how many, once, `sayAdvisories`)

  Work* = proc(st: Session, ctx: StepContext): seq[StepReport] {.
    closure, raises: [StoreError, DownloadError]
  .} ## a step, with what it was given bound

func ok*(d: Done): bool =
  ## Whether every step was done.
  d.failures.len == 0

func `&`*(a, b: Done): Done =
  ## What two runs of steps did.
  Done(
    said: a.said & b.said,
    failures: a.failures & b.failures,
    advisories: a.advisories + b.advisories,
  )

func text*(r: StepReport): string =
  ## What a step said, as the log has it (`line.plainText`: a command in backticks).
  r.line.plainText

func advisoryLine*(command: string, n: int, logged: bool): Line =
  ## What the screen says of advisories, as a warning: how many, and how to see them (if there is a log).
  let counts = counted(n, "advisory", "advisories")
  if logged:
    ~"{counts}, more: `nch log {command} advisory --last`"
  else:
    ~"{counts}"

proc sayAdvisories*(g: Globals, command: string, n: int) =
  ## Say how many advisories a command's work gave, and how to see them: once, at its end (`advisoryLine`).
  if n > 0:
    g.warn(advisoryLine(command, n, g.log.enabled))

proc runStep*(
    g: Globals, st: Session, command: string, shown: Shown, failed: string, work: Work
): Done =
  ## Do `work` as `command` (the name the log and a failure use), showing what `shown` says; what it said, and its
  ## failure (`failed` and the reason), come back.
  var live: Option[Live]
  var drawn = false
  let show = proc(lines: seq[Line], final: bool) {.closure, raises: [].} =
    if shown != shAll or not canLive():
      return
    if live.isNone:
      live = some(newTerminalLive(paintOf(g, osErr)))
    if final:
      if drawn:
        live.get.keep(lines)
      else:
        live.get.finish()
      live = none(Live)
    elif live.get.due():
      drawn = true
      live.get.show(lines)
  let say = proc(line: Line) {.closure, raises: [].} =
    if shown == shAll:
      g.showAll(osErr, @[line])
  let ctx = StepContext(g: g, command: command, show: show, say: say)
  try:
    result.said = work(st, ctx)
    for said in result.said:
      case said.kind
      of rkDone:
        g.log.log(lvInfo, command, leSaved, said.text)
        if shown == shAll:
          g.done(said.line)
      of rkDetail:
        g.log.log(lvInfo, command, leSaved, said.text)
      of rkWarning:
        g.log.log(lvWarn, command, leAdvisory, said.text)
        if shown == shAll:
          g.warn(said.line)
      of rkAdvisory:
        g.log.log(lvWarn, command, leAdvisory, said.text)
        inc result.advisories
  except StoreError, DownloadError:
    if live.isSome:
      live.get.finish() # (the display of a step that stopped)
    let why = failed & ": " & getCurrentExceptionMsg()
    result.failures.add why
    if shown != shNothing:
      discard failure(g, "nch " & command, why)

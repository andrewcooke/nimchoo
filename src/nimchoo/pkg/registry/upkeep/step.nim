## One step of work that follows a command (an upkeep, or what is done after an import), run the one way: the lines that
## follow it while it works (two live lines on a terminal, nothing otherwise, nothing left if it was quick), what it says
## it did (a line each, in the log, and on the screen or back to the caller), and its failure, which does not stop the
## steps after it.

import std/options
import ../../../core/[errors, globals, line, logfile, markup]
import ../../library/ui/[live, style]
import ../../spine/user/session

{.push raises: [].}

type
  StepReport* = object
    ## What a step says it did: a line for the screen and the log, in the style of what it is about (the selection has
    ## its own: `ui/vocabulary.selectedStyle`).
    text*: string
    style*: StyleName

  Show* = proc(lines: seq[Line], final: bool) {.closure, raises: [].}
    ## How a step shows work that takes a while: the lines that follow it, as often as it likes (`runStep` decides how
    ## often they are drawn, and whether at all: only on a terminal); `final` is the last frame, which stays on the screen.
    ## Library code does not print, so this is how the lines are drawn for it.

  Say* = proc(line: Line) {.closure, raises: [].}
    ## A line for the screen (the downloads a step makes say theirs through it).

  StepContext* = object
    ## What a step is given besides the database: the settings of the run (the cache, `--offline`, the log), the command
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

  Work* = proc(st: Session, ctx: StepContext): seq[StepReport] {.
    closure, raises: [StoreError, DownloadError]
  .} ## a step, with what it was given bound

func ok*(d: Done): bool =
  ## Whether every step was done.
  d.failures.len == 0

func `&`*(a, b: Done): Done =
  ## What two runs of steps did.
  Done(said: a.said & b.said, failures: a.failures & b.failures)

func lineOf*(r: StepReport): Line =
  ## What a step said, as a line in its style.
  ~"<{r.style} {r.text}>"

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
      g.log.log(lvInfo, command, leSaved, said.text)
      if shown == shAll:
        g.done(lineOf(said))
  except StoreError, DownloadError:
    if live.isSome:
      live.get.finish() # (the display of a step that stopped)
    let why = failed & ": " & getCurrentExceptionMsg()
    result.failures.add why
    if shown != shNothing:
      discard failure(g, "nch " & command, why)

## One step of work that follows a command (an upkeep, or what is done after an import), run the one way: the lines that
## follow it while it works (two live lines on a terminal, nothing otherwise, nothing left if it was quick), what it says
## it did (a line each, on the screen and in the log), and its failure, which is said and does not stop the steps after it.

import std/options
import ../../../core/[errors, globals, line, logfile, markup]
import ../../library/ui/[live, style]
import ../user/session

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

  Work* = proc(st: Session, ctx: StepContext): seq[StepReport] {.
    closure, raises: [StoreError, DownloadError]
  .} ## a step, with what it was given bound

proc runStep*(
    g: Globals, st: Session, command: string, quiet: bool, failed: string, work: Work
): bool =
  ## Do `work` as `command` (the name the log and a failure use), shown unless `quiet`; what it says goes to the log and,
  ## unless `quiet`, the screen.  False if it failed, which is said as `failed` and the reason.
  var live: Option[Live]
  var drawn = false
  let show = proc(lines: seq[Line], final: bool) {.closure, raises: [].} =
    if quiet or not canLive():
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
  let ctx = StepContext(
    g: g,
    command: command,
    show: show,
    say: proc(line: Line) {.closure, raises: [].} =
      g.showAll(osErr, @[line]),
  )
  try:
    for said in work(st, ctx):
      g.log.log(lvInfo, command, leSaved, said.text)
      if not quiet:
        g.done(~"<{said.style} {said.text}>")
    true
  except StoreError, DownloadError:
    if live.isSome:
      live.get.finish() # (the display of a step that stopped)
    discard failure(g, "nch " & command, ~"{failed}: {getCurrentExceptionMsg()}")
    false

## The live display of `nch import` (see pkg/library/ui/live.nim): the line of every step (`sinks.importProgress`),
## which follows the run and is replaced, when it ends, by the same line done.  Nothing is printed per file; failures
## are counted here and written in the log.  The sink only keeps the counts and asks the Live when to draw.

import ../../../core/globals
import ../../library/ui/[live, style, vocabulary]
import ./[events, sinks]

{.push raises: [].}

proc liveSink*(
    l: Live,
    logged: bool,
    stdoutWrite, stderrWrite: proc(l: Line) {.closure, raises: [].},
): Sink =
  ## Show the run on `l`.  When it ends the line is removed, `stdoutWrite` gets the same line done and how to see the
  ## duplicates, and `stderrWrite` any notes and how to see the failures (`nch log ...`, if there is a log).
  var sum = Summary()
  result = proc(ev: ImportEvent) {.closure, raises: [].} =
    case ev.kind
    of evStart:
      sum.total = ev.total
    of evFileStart:
      discard
    of evFileDone:
      sum.tally(ev)
    of evFinish:
      l.finish()
      stdoutWrite doneLine(progressLine(importProgress(sum), true))
      for l in duplicateLines(sum, logged):
        stderrWrite warnLine(l)
      for l in failedLines(sum, logged):
        stderrWrite warnLine(l)
      for note in ev.summary.warnings:
        stderrWrite warnLine(note)
      return
    if l.due():
      l.show(@[progressLine(importProgress(sum), false)])

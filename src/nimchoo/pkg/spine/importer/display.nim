## The live display of `nch import` (see pkg/library/ui/live.nim): two lines that follow the
## run and are left on screen, final numbers and all, when it ends.  Nothing is
## printed per file; failures are counted here and written in the log.
##
##     importing 1,204 / 3,000 files   2018-08-27-rec.fit
##     imported 3 · unchanged 1,196 · failed 5 (no activity 4, bad format 1) · advisories 17
##
## `renderImport` is a pure function of the counts, so it is tested without a
## terminal; the sink only keeps the counts and asks the Live when to draw.

import std/os
import ../../../core/[globals, markup]
import ../../library/ui/[live, style, units, vocabulary]
import ./[events, sinks]

{.push raises: [].}

func renderImport*(sum: Summary, index: int, current: string): seq[Line] =
  ## The lines for the run so far: file number `index` (the one being looked
  ## at, `current`, if any) of `sum.total`.  What is zero is left out, except
  ## imported and failed.
  var first = progressLine("importing", index, sum.total, "file", "files")
  if current.len > 0:
    first.add ~"<hide    {current}>"
  var parts: seq[Line]
  template part(l: Line) =
    parts.add l

  # the styles are those of the events of the same name (pkg/library/ui/vocabulary.nim)
  part ~"<{leImported} imported {count(sum.imported)}>"
  if sum.duplicates > 0:
    part ~"<{leDuplicate} duplicates {count(sum.duplicates)}>"
  if sum.unchanged > 0:
    part ~"<{leUnchanged} unchanged {count(sum.unchanged)}>"
  if sum.monitor > 0:
    part ~"<{leUnchanged} monitor {count(sum.monitor)}>"
  if sum.known > 0:
    part ~"<{leUnchanged} known failures {count(sum.known)}>"
  if sum.failed > 0:
    part ~"<{leFailed} failed {count(sum.failed)} ({failureBreakdown(sum)})>"
  else:
    part ~"<{leUnchanged} failed 0>" # (nothing to see: dim)
  if sum.advisories > 0:
    part ~"<{leAdvisory} advisories {count(sum.advisories)}>"
  @[first, tallyLine(parts)]

proc liveSink*(
    l: Live,
    logged: bool,
    stdoutWrite, stderrWrite: proc(l: Line) {.closure, raises: [].},
): Sink =
  ## Show the run on `l`.  When it ends the last frame stays on screen, then
  ## `stdoutWrite` gets the done line, and `stderrWrite` any notes and the hint
  ## about how to look for more (`nch log ...`, if there is a log).
  var sum = Summary()
  var index = 0
  var current = ""
  result = proc(ev: ImportEvent) {.closure, raises: [].} =
    case ev.kind
    of evStart:
      sum.total = ev.total
    of evFileStart:
      index = ev.startIndex
      current = extractFilename(ev.startPath)
    of evFileDone:
      sum.tally(ev)
      index = ev.index
    of evFinish:
      l.keep(renderImport(sum, sum.done, ""))
      stdoutWrite doneLine(importedLine(sum, logged))
      for l in failedLines(sum, logged):
        stderrWrite warnLine(l)
      for note in ev.summary.warnings:
        stderrWrite warnLine(note)
      return
    if l.due():
      l.show(renderImport(sum, index, current))

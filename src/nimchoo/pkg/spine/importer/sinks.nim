## Sinks for the events of `nch import` (events.nim): what to do with them.
## The plain sink prints the lines `nch import` prints when its output is not a
## terminal; the pure function behind it is `plainLines`, so tests can check the
## text without a terminal.  (The live display and the log are in other modules.)
##
## The words are the same everywhere (screen, log, hints): `imported`,
## `duplicate` (the same content was imported before), `unchanged` (the file is
## as when last looked at), `known failure`, `failed`, and `advisory` (something
## noticed in a file that was imported anyway).

import std/[strutils, tables]
import ../../../core/[globals, line, logfile, markup]
import ../../library/ui/[units, vocabulary]
import ../../library/warnings/warnings
import ./[cmdname, events, failure]

{.push raises: [].}

type Lines* = object
  ## What one event prints: styled lines, the path of a file in `file`.
  stdout*, stderr*: seq[Line]

func extrasText(c: Counts): string =
  ## ", 8,396 readings" for what import steps wrote (nothing if they wrote none).
  for x in c.extras:
    if x.n > 0:
      result.add ", " & counted(x.n, x.one, x.many)

func countsText*(c: Counts): string =
  ## What a file that was imported made: "2 activities, 3 stretches, 4,000 coordinates, 8,396 readings" (on the
  ## screen and in the log).
  counted(c.activities, "activity", "activities") & ", " &
    counted(c.stretches, "stretch", "stretches") & ", " &
    counted(c.coords, "coordinate", "coordinates") & extrasText(c)

func duplicateText*(sameAs: string): string =
  ## Why a file is a duplicate: "same content as PATH", or "already imported" (its own content, under another time).
  if sameAs.len > 0:
    "same content as " & sameAs
  else:
    "already imported"

func outcomeWord(o: Outcome): string =
  ## The word of an outcome on the screen: those that are events of the log are its words (`LogEvent`).
  case o
  of oImported:
    $leImported
  of oDuplicate:
    $leDuplicate
  of oUnchanged:
    $leUnchanged
  of oKnownFailure:
    "known"
  of oFailed:
    $leFailed
  of oMonitor:
    "monitor"

func widestOutcome(): int =
  for o in Outcome:
    result = max(result, outcomeWord(o).len)

const outcomeWidth = widestOutcome() + 1
  ## the words of the outcomes are padded to this (and a space), so that the paths line up

func outcomeText*(o: Outcome): string =
  ## The word of an outcome, padded so that the paths after it line up.
  let w = outcomeWord(o)
  w & spaces(outcomeWidth - w.len)

func advisoryLines(path: string, ws: seq[Warning]): seq[Line] =
  ## One line per kind of advisory in a file: the first of its kind, and how
  ## many more there were.
  var count: Table[WarningKind, int]
  for w in ws:
    count.mgetOrPut(w.kind, 0) += 1
  var shown: seq[WarningKind]
  for w in ws:
    if w.kind in shown:
      continue
    shown.add w.kind
    let more = count.getOrDefault(w.kind) - 1
    let extra =
      if more > 0:
        " (and " & count(more) & " more like it)"
      else:
        ""
    result.add ~"advisory: <file {path}>: offset {w.offset}: {w.msg}{extra}"

func fileLine(before, path, after: string): Line =
  ## A line about a file: its path in `file`.
  ~"{before}<file {path}>{after}"

func failureBreakdown*(s: Summary): string =
  ## "no activity 4, bad format 1": the failures by kind ("" if none).
  var parts: seq[string]
  for k in FailureKind:
    if k != fkMonitor and s.failures[k] > 0:
      parts.add k.label & " " & count(s.failures[k])
  parts.join(", ")

func summaryLine*(s: Summary): Line =
  ## "1,113 files, 1,112 imported, 1 duplicate, 0 failed, 85 advisories": what is
  ## zero is left out, except imported and failed.
  var text = counted(s.done, "file", "files") & ", " & count(s.imported) & " imported"
  if s.duplicates > 0:
    text.add ", " & counted(s.duplicates, "duplicate", "duplicates")
  if s.unchanged > 0:
    text.add ", " & count(s.unchanged) & " unchanged"
  if s.monitor > 0:
    text.add ", " & count(s.monitor) & " monitor"
  text.add ", " & count(s.failed) & " failed"
  let kinds = failureBreakdown(s)
  if kinds.len > 0:
    text.add " (" & kinds & ")"
  result = plain(text)
  if s.known > 0:
    result.add ~", {counted(s.known, \"known failure\", \"known failures\")} (use `--slow` to retry)"
  if s.advisories > 0:
    result.add plain(", " & counted(s.advisories, "advisory", "advisories"))

func readLine*(sum: Summary): Line =
  ## The line after the files are read: their summary.  It does not say "done:", because what follows (the names, the
  ## selection) is not over yet.  The same on the screen and in the plain output.
  ~"read: " & summaryLine(sum)

func moreHint*(s: Summary, logged: bool, later = 0): Line =
  ## How to see more, the last line of an import: `nch log` with the words of what happened, such as
  ## "more: `nch log import failed duplicate --last`" (the latest import only), after how many advisories the steps that
  ## followed the files gave (`later`).  Empty if there is nothing to look into or no log.
  if not logged:
    return @[]
  var words: seq[string]
  if s.failed > 0:
    words.add $leFailed
  if s.duplicates > 0:
    words.add $leDuplicate
  if s.advisories + later > 0:
    words.add $leAdvisory
  if words.len == 0:
    return @[]
  let named = words.join(" ")
  let hint = ~"more: `nch log {commandName} {named} --last`"
  if later > 0:
    let n = counted(later, "advisory", "advisories")
    ~"<warn {n}> after the files were read, " & hint
  else:
    hint

func plainLines*(ev: ImportEvent, quiet: bool, logged = false): Lines =
  ## The lines to print for an event.  Failures, advisories and the summary are
  ## always printed; the line for each file that went well is not if `quiet`.
  case ev.kind
  of evStart, evFileStart:
    discard
  of evFileDone:
    case ev.outcome
    of oImported:
      if not quiet:
        result.stdout.add fileLine(
          outcomeText(oImported), ev.path, "  (" & countsText(ev.counts) & ")"
        )
    of oDuplicate:
      if not quiet:
        if ev.sameAs.len > 0:
          result.stdout.add fileLine(
            outcomeText(oDuplicate), ev.path, "  (same content as "
          ) & ~"<file {ev.sameAs}>)"
        else:
          result.stdout.add fileLine(
            outcomeText(oDuplicate), ev.path, "  (" & duplicateText("") & ")"
          )
    of oUnchanged:
      if not quiet:
        result.stdout.add fileLine(outcomeText(oUnchanged), ev.path, "")
    of oKnownFailure:
      if not quiet:
        result.stdout.add fileLine(outcomeText(oKnownFailure), ev.path, "") &
          ~"  (failed before: " & ev.message & ~")"
    of oMonitor:
      discard
    # (expected, and there may be thousands: only counted)
    of oFailed:
      result.stdout.add fileLine(outcomeText(oFailed), ev.path, "") & ~": " & ev.message
    result.stderr.add advisoryLines(ev.path, ev.advisories)
  of evFinish:
    for note in ev.summary.warnings:
      result.stderr.add warnLine(note)
    result.stdout.add readLine(ev.summary)

proc plainSink*(g: Globals, quiet: bool, logged = false): Sink =
  ## Print the plain lines as the events come.  `logged`: there is a log, so the
  ## hint at the end can say how to look in it.
  result = proc(ev: ImportEvent) {.closure, raises: [].} =
    let lines = plainLines(ev, quiet, logged)
    g.showAll(osOut, lines.stdout)
    if lines.stdout.len > 0 and lines.stderr.len > 0:
      try:
        stdout.flushFile()
      # (so the two streams stay in order in a pipe)
      except IOError:
        discard
    g.showAll(osErr, lines.stderr)

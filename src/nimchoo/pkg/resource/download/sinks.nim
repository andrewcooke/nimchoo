## Where download events go: into the log (every download, whichever command asked for it) and onto
## the screen (one line each, on stderr, so a pause for the network is explained).

import std/options
import ../../../core/logfile
import ../../library/ui/[live, style, units]
import ./[fetch, spinner]

{.push raises: [].}

func fanOut*(sinks: seq[Sink]): Sink =
  ## One sink that passes each event to all of `sinks`.
  result = proc(ev: DownloadEvent) {.closure, raises: [].} =
    for s in sinks:
      s(ev)

proc logSink*(l: Log, command: string): Sink =
  ## Write the events to the log as `command`: `downloaded` (info) and `failed` (error).
  result = proc(ev: DownloadEvent) {.closure, raises: [].} =
    case ev.kind
    of deStarting:
      l.log(lvInfo, command, leNote, "need " & ev.reason & "  " & ev.url)
    of deProgress, deReading, deFinished, deWorking, deWorkDone:
      discard # (the log has the start and the end)
    of deDownloaded:
      l.log(
        lvInfo,
        command,
        leDownloaded,
        ev.url & "  " & $humanBytes(ev.size) &
          (if ev.kept.isSome: "  " & ev.kept.get else: ""),
      )
    of deFailed:
      l.log(lvError, command, leFailed, ev.url & "  " & ev.why)

proc screenSink*(write: proc(line: Line) {.closure, raises: [].}): Sink =
  ## Say each event, as a line (the progress is not: there is no animation without a terminal; the end of the command's
  ## own job is, as what was done: "named 37 activities: ...").
  result = proc(ev: DownloadEvent) {.closure, raises: [].} =
    if ev.kind == deWorkDone and ev.said.isSome:
      write(plain(ev.said.get))
    elif ev.kind notin {deProgress, deReading, deFinished, deWorking, deWorkDone}:
      write(
        if ev.kind == deFailed:
          failedLine(ev.url, ev.why)
        else:
          plain(describe(ev))
      )

proc liveSink*(
    paint: Paint,
    maker: proc(paint: Paint): Live {.nimcall, raises: [].} = newTerminalLive,
): Sink =
  ## Say a download on one line that turns a spinner (see spinner.nim) while the file comes and while it is read, and that
  ## stays on the screen at the end.  A file that is already in the cache and is only read gets the line and the spinner
  ## too, if the reading takes a moment, and the line goes at the end.
  var sp: Spinner
  var downloaded = false # this line is of a file that came now: it stays
  var label, url = ""
  var job = ""
    # the command's own job that is going on ("naming 1,112 activities"), if any
  proc endLine(ending: Ending, message = "") =
    if sp != nil:
      sp.stop(ending, message)
      sp = nil

  result = proc(ev: DownloadEvent) {.closure, raises: [].} =
    case ev.kind
    of deStarting:
      endLine(if downloaded: enKeep else: enClear)
        # (the last file's line, if it was not ended)
      downloaded = false
      label = ev.wanted
      url = ev.url
      sp = startSpinner(maker, paint, label, url)
    of deProgress:
      discard # (the size is said when the line is done)
    of deDownloaded:
      downloaded = true
      if sp != nil:
        sp.setSize(ev.size)
    of deReading:
      if sp == nil:
        downloaded = false
        sp = startSpinner(maker, paint, ev.label, ev.url)
    of deFinished:
      endLine(if downloaded: enKeep else: enClear)
      downloaded = false
      if job.len > 0:
        sp = startSpinner(maker, paint, "", "", job) # (the job goes on)
    of deWorking:
      endLine(enClear)
      job = ev.label
      sp = startSpinner(maker, paint, "", "", job)
    of deWorkDone:
      if sp == nil and ev.said.isSome:
        sp = startSpinner(maker, paint, "", "", job)
      endLine(if ev.said.isSome: enKeep else: enClear, ev.said.get(""))
      job = ""
      downloaded = false
    of deFailed:
      if sp != nil:
        endLine(enFailed, ev.why)
      else:
        maker(paint).keep(@[failedLine(ev.url, ev.why)])
      downloaded = false

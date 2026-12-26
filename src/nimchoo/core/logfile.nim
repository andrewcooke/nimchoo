## The log file: one line per event, appended, with rotation.  Where it is,
## and what a line looks like, are in the functions below; nothing here knows
## about any command.  A line is
##
##     2026-11-02T23:10:34Z INFO  import    duplicate  text
##     time                 level command   event      text
##
## where the command is what the user ran (its name) and the event is one of the shared
## words, `LogEvent` below (the looks they are shown in are in pkg/library/ui/vocabulary.nim).
##
## Logging must never break the work: a log that cannot be opened is disabled
## (`problem` says why, for the caller to mention once), and a write that
## fails is ignored.  A nil `Log` is a disabled log.
##
## Several processes write to it at once (a server, its workers, a command), so nothing is held: each line is one write at
## the end of the file that has the log's name then (another process may have rotated it).

import std/[options, os, strutils, times]

{.push raises: [].}

type LogEvent* = enum
  ## the shared words of the log (their looks are in pkg/library/ui/vocabulary.nim)
  leStart = "start" ## a command begins its work (the number of things)
  leRun = "run" ## the dispatcher: a command was run (with its arguments)
  leExit = "exit" ## ... and ended (with its exit status)
  leImported = "imported" ## something was made (a file's activities were stored)
  leDuplicate = "duplicate" ## the same content was imported before
  leUnchanged = "unchanged" ## nothing to do: as last time
  leFailed = "failed" ## it did not work
  leAdvisory = "advisory" ## something noticed in what was processed anyway
  leNote = "note" ## something about the run itself
  leDone = "done" ## a command ends its work (the totals)
  leDeleted = "deleted" ## data was removed
  leDownloaded = "downloaded" ## a file was fetched from the network
  leSaved = "saved" ## something was kept (the selection)
  leServed = "served" ## the web server answered a request
  leDenied = "denied" ## ... or refused one
  leTheme = "theme"
    ## the theme: a tie between its rules met while drawing (`core/theme`), or a theme that could not be used

type
  Level* = enum
    lvInfo = "INFO "
    lvWarn = "WARN "
    lvError = "ERROR"

  Clock* = proc(): Time {.closure, raises: [].}

  Log* = ref object
    now: Clock
    path*: string ## where it is
    problem*: Option[string] ## why the log is disabled (none if it is not)

const
  defaultMaxBytes = 5_000_000
  defaultKeep = 3
  commandWidth = 8 ## columns of the command (longer ones push the rest along)
  eventWidth = 9 ## ... and of the event

func logPath*(nchLog, xdgState, home: Option[string]): Option[string] =
  ## Where the log goes, given the environment variables NCH_LOG and
  ## XDG_STATE_HOME and the home directory.  NCH_LOG wins, and empty switches
  ## logging off; a relative XDG_STATE_HOME is ignored (as the XDG spec says).
  if nchLog.isSome:
    return
      if nchLog.get.len > 0:
        nchLog
      else:
        none(string)
  if xdgState.isSome and xdgState.get.isAbsolute:
    return some(xdgState.get / "nch" / "nch.log")
  if home.isSome and home.get.len > 0:
    return some(home.get / ".local" / "state" / "nch" / "nch.log")
  none(string)

proc envOpt*(name: string): Option[string] =
  ## The variable of the environment `name`, if it is set (perhaps to "").
  if existsEnv(name):
    some(getEnv(name))
  else:
    none(string)

proc envLogPath*(): Option[string] =
  ## `logPath` for the real environment.
  logPath(envOpt("NCH_LOG"), envOpt("XDG_STATE_HOME"), envOpt("HOME"))

proc logLine*(
    t: Time, level: Level, command: string, event: LogEvent, text: string
): string =
  ## "2026-11-02T09:14:03Z INFO  import    duplicate  text": one line, whatever
  ## `text` holds.
  const fmt = initTimeFormat("yyyy-MM-dd'T'HH:mm:ss'Z'")
  t.utc.format(fmt) & " " & $level & " " & command.alignLeft(commandWidth) & "  " &
    ($event).alignLeft(eventWidth) & "  " & text.replace('\n', ' ').replace('\r', ' ')

type LogFields* = object
  ## A line of the log taken apart (`parseLogLine`): where its level and event words are, for colouring.
  level*: Level
  command*: string
  event*: LogEvent
  levelStart*, levelEnd*, eventStart*, eventEnd*: int

const stampLength = 20 ## "2026-11-02T23:10:34Z"

func parseEvent*(s: string): Option[LogEvent] =
  ## The event whose word is `s`.
  for e in LogEvent:
    if $e == s:
      return some(e)
  none(LogEvent)

func parseLevel(word: string): Option[Level] =
  for l in Level:
    if ($l).strip == word:
      return some(l)
  none(Level)

func parseLogLine*(raw: string): Option[LogFields] =
  ## The fields of a line as `logLine` writes it (time, level, command, event, then the text); none for a line of any other
  ## shape (from an older version).  The reader of what the writer writes, beside it, so that they cannot drift.
  var tokens: seq[tuple[word: string, start, stop: int]]
  var i = 0
  while i < raw.len and tokens.len < 4:
    while i < raw.len and raw[i] == ' ':
      inc i
    let start = i
    while i < raw.len and raw[i] != ' ':
      inc i
    if i > start:
      tokens.add (raw[start ..< i], start, i)
  if tokens.len < 4 or tokens[0].word.len != stampLength or
      not tokens[0].word.endsWith("Z"):
    return none(LogFields)
  let level = parseLevel(tokens[1].word)
  let event = parseEvent(tokens[3].word)
  if level.isNone or event.isNone:
    return none(LogFields)
  some(
    LogFields(
      level: level.get,
      command: tokens[2].word,
      event: event.get,
      levelStart: tokens[1].start,
      levelEnd: tokens[1].stop,
      eventStart: tokens[3].start,
      eventEnd: tokens[3].stop,
    )
  )

proc rotate*(path: string, maxBytes = defaultMaxBytes, keep = defaultKeep) =
  ## If the log is over `maxBytes`: `path` becomes `path.1`, `.1` becomes
  ## `.2`, and so on; what would become `.keep+1` is deleted.  Best effort.
  try:
    if not fileExists(path) or getFileSize(path) <= maxBytes:
      return
    removeFile path & "." & $keep
    for i in countdown(keep - 1, 1):
      if fileExists(path & "." & $i):
        moveFile path & "." & $i, path & "." & $(i + 1)
    moveFile path, path & ".1"
  except OSError, IOError:
    discard

proc realClock(): Time {.raises: [].} =
  getTime()

proc append(path, text: string) {.raises: [IOError].} =
  ## The text at the end of the file, in one write (its buffer holds it all), so that no other process's is inside it.
  var f: File
  if not open(f, path, fmAppend, bufSize = text.len + 1):
    raise newException(IOError, "cannot open " & path)
  defer:
    f.close()
  f.write text

proc openLog*(
    path: string, maxBytes = defaultMaxBytes, keep = defaultKeep, now: Clock = realClock
): Log =
  ## The log at `path` (made, and its directory, if need be), rotated first.  If it cannot be written to the result is a
  ## disabled log whose `problem` says why.
  result = Log(now: now, path: path)
  try:
    createDir parentDir(path)
    rotate path, maxBytes, keep
    append path, ""
  except OSError, IOError:
    result.problem = some("cannot open " & path & ": " & getCurrentExceptionMsg())

func enabled*(l: Log): bool =
  ## Whether there is a log file to write to.
  not l.isNil and l.problem.isNone

proc log*(l: Log, level: Level, command: string, event: LogEvent, text: string) =
  ## Append a line: it is in the file when this returns.
  if not l.enabled:
    return
  try:
    append l.path, logLine(l.now(), level, command, event, text) & "\n"
  except IOError:
    discard

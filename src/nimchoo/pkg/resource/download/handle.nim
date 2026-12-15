## The way a command's work gets at downloads: `Downloads`, a handle holding the directory they go in, the network and
## the disk (made-up ones in tests), where events are told, and `--no-network`.  `openDownloads(g, ...)` makes it for a
## command (the cache, the log and the screen); a package that needs a file asks `fetched`, and says what could not be
## had with `couldNot`.  So the packages that download (`names`, `altitude`) know nothing of caches or sinks.

import std/[options, os]
import ../../../core/[errors, globals, line]
import ../../library/ui/live
import ../cache/cache
import ./[fetch, sinks, sources]

{.push raises: [].}

type Downloads* = object
  dataDir*: string ## where the sources' files are kept (a directory each)
  env*: Env
  sink*: Sink
  offline*: bool
    ## `--no-network`: nothing is fetched (what is in the cache is used); what would need the network is an OfflineError
  lastFailure: ref Option[string]
    ## what the last failed download said, if one did (for the error that is raised)

func newDownloads*(dataDir: string, env: Env, sink: Sink): Downloads =
  ## The handle.  A failed download is told to `sink` and also kept, to be the message of the DownloadError.
  let last = new(Option[string])
  let told = proc(ev: DownloadEvent) {.closure, raises: [].} =
    if ev.kind == deFailed:
      last[] = some(describe(ev))
    sink(ev)
  Downloads(dataDir: dataDir, env: env, sink: told, lastFailure: last)

proc openDownloads*(
    g: Globals, command: string, say: proc(line: Line) {.closure, raises: [].}
): Option[Downloads] =
  ## The downloads of `command` (the name the log uses), honouring `--no-network`.  None if there is no cache directory to
  ## keep them in.  `say` is where they are told on the screen (a line each).
  let cache = cacheDir()
  if cache.isNone:
    return none(Downloads)
  let screen =
    if canLive():
      liveSink(paintOf(g, osErr))
    else:
      screenSink(say)
  var d = newDownloads(
    dataDir(cache.get), realEnv(), fanOut(@[logSink(g.log, command), screen])
  )
  d.offline = g.offline
  some(d)

proc couldNot*(d: Downloads, what: string): ref DownloadError =
  ## The error for something that could not be had: what was wanted, and why (the last failure told); an OfflineError
  ## when `--no-network` is the reason.
  if d.offline:
    return (ref OfflineError)(msg: "cannot get " & what & " (`--no-network`)")
  (ref DownloadError)(
    msg:
      "cannot get " & what &
      (if d.lastFailure[].isSome: ": " & d.lastFailure[].get
      else: "")
  )

proc fetched*(d: Downloads, src: Source, arg = ""): Option[string] =
  ## The source's file: in the cache already, or fetched now; with `--no-network` only the first.  None if it could not be had
  ## (`couldNot` says it).
  if d.offline:
    return cachedPath(d.dataDir, src, arg)
  fetchSource(d.env, d.sink, d.dataDir, src, arg)

proc fetchedBytes*(d: Downloads, src: Source, arg = ""): Option[string] =
  ## What the server gives for a source that is not kept; none with `--no-network`, or if it could not be had (`couldNot`
  ## says it).
  if d.offline:
    return none(string)
  fetchBytes(d.env, d.sink, d.dataDir, src, arg)

proc refuse*(d: Downloads, src: Source, why: string, path: string, arg = "") =
  ## A file that came but cannot be read: say so, and delete it so that it is fetched again.
  d.sink(
    DownloadEvent(kind: deFailed, source: src.name, url: urlFor(src, arg), why: why)
  )
  try:
    removeFile(path)
  except OSError:
    discard

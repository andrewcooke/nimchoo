## The way a command's work gets at downloads: `Downloads`, a handle holding the directory they go in, the network and
## the disk (made-up ones in tests), where events are told, and `--no-network`.  `openDownloads(g, ...)` makes it for a
## command (the cache, the log and the screen); a package that needs a file asks `fetched`, and says what could not be
## had with `couldNot`.  So the packages that download (`names`, `altitude`) know nothing of caches or sinks.
##
## A handle remembers the addresses that failed, and why, for as long as it lives (it is opened for one piece of work: an
## upkeep task, a command, a request of the map): one asked for again
## fails at once, without the network, so that work that goes on past a failure (naming one segment after another) does
## not wait for the same timeout again and again.

import std/[options, os, tables]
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
  failures: ref Table[string, string]
    ## the addresses that failed in this run, and what was said of each: not asked for again

func newDownloads*(dataDir: string, env: Env, sink: Sink): Downloads =
  ## The handle.  A failed download is told to `sink` and also kept, to be the message of the DownloadError.
  let last = new(Option[string])
  let failures = new(Table[string, string])
  let told = proc(ev: DownloadEvent) {.closure, raises: [].} =
    if ev.kind == deFailed:
      last[] = some(describe(ev))
      failures[][ev.url] = describe(ev)
    sink(ev)
  Downloads(
    dataDir: dataDir, env: env, sink: told, lastFailure: last, failures: failures
  )

proc failedBefore(d: Downloads, src: Source, arg: string): bool =
  ## Whether the source's address failed earlier in this run (then what was said of it is the last failure again).
  let url = urlFor(src, arg)
  if url notin d.failures[]:
    return false
  d.lastFailure[] = some(d.failures[].getOrDefault(url))
  true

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
  let cached = cachedPath(d.dataDir, src, arg)
  if cached.isSome:
    return cached
  if d.failedBefore(src, arg):
    return none(string)
  fetchSource(d.env, d.sink, d.dataDir, src, arg)

proc fetchedBytes*(d: Downloads, src: Source, arg = ""): Option[string] =
  ## What the server gives for a source that is not kept; none with `--no-network`, or if it could not be had (`couldNot`
  ## says it).
  if d.offline or d.failedBefore(src, arg):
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

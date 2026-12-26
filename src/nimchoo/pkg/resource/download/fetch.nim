## Fetching a source into the cache: the one place where nch uses the network.
##
## Before anything is fetched the room is checked (the cache's disk must keep 500 MB free after the file,
## and its contents, are in) and so is the size the server announces against the most the source may
## be; what comes back is checked (a zip must be one, and hold the entry expected) and is written
## atomically, so a file in the cache is whole.  Nothing is printed: what happens is told to a `Sink`
## as events (a command passes a sink that logs and says them; a test passes one that collects them),
## and a file already in the cache is returned without a word.  The network and the disk are
## passed in (`Env`), so tests serve made-up bytes and a made-up amount of room.

import std/[httpclient, options, os, strutils, tables]
import ../../../core/[errors, line, markup]
import ../../library/atomic/atomic
import ../../library/lookup/lookup
import ../../library/ui/units
import ../../library/zip/[gzipbytes, zipbytes, zipchild]
import ./sources
when defined(posix):
  import std/posix

{.push raises: [].}

const
  reserveBytes = 500'i64 * 1024 * 1024 ## left free on the disk after a download
  spaceFactor = 3'i64 ## the file, and what is made from it (the database, a copy)
  project = "https://github.com/andrewcooke/nimchoo"
  userAgent = "nimchoo (" & project & ")"
    ## who asks: the program, and where it is (sent as the referrer too, which some services' policies ask for)

type
  FetchResult* = object
    status*: int
    case ok*: bool
    of true:
      body*: string
      headers*: seq[tuple[name, value: string]] ## the names in lower case
    of false:
      message*: string ## why not

  Tick* = proc(done, total: int64) {.closure, raises: [].}
    ## told how much has come (`total` 0: not known)

  Fetcher* = object
    head*: proc(url: string): Option[int64] {.closure, raises: [].}
      ## the size the server announces
    get*: proc(url: string): FetchResult {.closure, raises: [].}
    getTelling*: proc(url: string, tick: Tick, maxBytes: int64): FetchResult {.
      closure, raises: []
    .}
      ## like `get`, but tells `tick` as the body comes, and stops reading when more than `maxBytes` have come (what the
      ## server announced is a claim; this is the limit on what arrives).  nil: the fetcher cannot, and `get` is used

  Env* = object
    fetcher*: Fetcher
    freeBytes*: proc(dir: string): Option[int64] {.closure, raises: [].}
      ## room on the disk holding `dir`
    inflater*: Inflater
      ## how the zips it fetched are inflated (nil: here; the real one does it in a child with a memory ceiling)

  EventKind* = enum
    deStarting
    deProgress
    deDownloaded
    deReading
    deFinished
    deFailed
    deWorking
    deWorkDone
      ## deWorking / deWorkDone: a command's own long job (naming the activities) begins and ends, said with a spinner
      ## that steps aside for the downloads inside it.  The first four: a file is wanted, some of it came, all of it
      ## came; then the consumer reads it (deReading, also for a file that was already in the cache) and is done with it
      ## (deFinished)

  DownloadEvent* = object ## What happened, with what each kind has to say.
    source*: string ## the source's name ("" for a command's own job)
    url*: string ## ("" for a command's own job)
    case kind*: EventKind
    of deStarting:
      wanted*: string ## a few words for the screen: what is wanted ("locations in CL")
      reason*: string ## why it is wanted
    of deProgress:
      came*: int64 ## how much has come
      total*: Option[int64] ## how big it will be, if known
    of deDownloaded:
      kept*: Option[string] ## where it is kept (none: handed to the caller)
      size*: int64
    of deReading, deWorking:
      label*: string
        ## what is read ("locations in CL"), or the job ("naming 2 activities")
    of deFinished:
      discard
    of deFailed:
      why*: string
    of deWorkDone:
      said*: Option[string]
        ## what the job did, to keep on the screen; none: it failed, and its line goes

  Sink* = proc(ev: DownloadEvent) {.closure, raises: [].}

func shortUrl*(url: string): string =
  ## The address without "https://" (or "http://"), for the screen.
  if url.startsWith("https://"):
    url[8 .. ^1]
  elif url.startsWith("http://"):
    url[7 .. ^1]
  else:
    url

func failedLine*(url, message: string): Line =
  ## "cannot download example.com/x.zip: timed out", in `bad`: the one line for a download that failed, wherever it is
  ## shown.
  ~"<bad cannot download {shortUrl(url)}: {message}>"

func describe*(ev: DownloadEvent): string =
  ## One line for people.
  case ev.kind
  of deStarting:
    "need " & ev.wanted & ": " & shortUrl(ev.url)
  of deProgress:
    "downloading " & shortUrl(ev.url) & " (" & $humanBytes(ev.came) & ")"
  of deDownloaded:
    "downloaded " & shortUrl(ev.url) & " (" & $humanBytes(ev.size) & ")"
  of deReading:
    "reading " & shortUrl(ev.url)
  of deFinished, deWorking, deWorkDone:
    ""
  of deFailed:
    failedLine(ev.url, ev.why).plainText

# --- the real network and disk

type TooBig* = object of CatchableError
  ## more has come than the limit allows: the download is stopped

proc checkProgress*(progress, maxBytes: int64) {.raises: [TooBig].} =
  ## Called as the body comes, with the bytes so far: stops the download once more than `maxBytes` have come.  (The
  ## size the server announces is only a claim; this is the limit on what really arrives.)  `httpclient` reports at
  ## most once a second, so what has come can pass the limit by up to a second of the link's speed: the memory is
  ## bounded, not exact.
  if progress > maxBytes:
    raise newException(
      TooBig,
      "more than the " & $humanBytes(maxBytes) &
        " allowed came; the download was stopped",
    )

proc realFetcher*(timeoutMs = 60_000): Fetcher =
  ## HTTP and HTTPS by `std/httpclient` (HTTPS needs the program built with -d:ssl and OpenSSL installed).
  result.head = proc(url: string): Option[int64] {.closure, raises: [].} =
    try:
      let c = newHttpClient(
        userAgent = userAgent,
        timeout = timeoutMs,
        headers = newHttpHeaders({"Referer": project}),
      )
      defer:
        c.close()
      let r = c.head(url)
      if r.code.is2xx and r.headers.hasKey("content-length"):
        return some(parseBiggestInt(r.headers["content-length"]))
    except CatchableError:
      discard
    except Exception as e:
      # (httpclient is declared to raise anything: what is not catchable is a bug)
      raiseAssert e.msg
  result.getTelling = proc(
      url: string, tick: Tick, maxBytes: int64
  ): FetchResult {.closure, raises: [].} =
    try:
      let c = newHttpClient(
        userAgent = userAgent,
        timeout = timeoutMs,
        headers = newHttpHeaders({"Referer": project}),
      )
      defer:
        c.close()
      c.onProgressChanged = proc(
          total, progress, speed: BiggestInt
      ) {.closure, gcsafe, raises: [TooBig].} =
        {.cast(gcsafe).}: # (the sink is ours and runs in this thread)
          if tick != nil:
            tick(int64(progress), int64(max(total, 0)))
          checkProgress(int64(progress), maxBytes)
      let r = c.get(url)
      if r.code.is2xx:
        var headers: seq[tuple[name, value: string]]
        for name, value in r.headers.pairs:
          headers.add (name.toLowerAscii, value)
        return
          FetchResult(ok: true, status: int(r.code), body: r.body, headers: headers)
      return FetchResult(
        ok: false, status: int(r.code), message: "the server said " & r.status
      )
    except TooBig as e:
      return FetchResult(ok: false, message: e.msg)
    except CatchableError as e:
      return FetchResult(ok: false, message: e.msg)
    except Exception as e:
      # (httpclient is declared to raise anything: what is not catchable is a bug)
      raiseAssert e.msg
  let telling = result.getTelling
  result.get = proc(url: string): FetchResult {.closure, raises: [].} =
    telling(url, nil, high(int64))

proc realFreeBytes(dir: string): Option[int64] {.raises: [].} =
  ## Room left on the disk that holds `dir` (or the nearest directory above it that exists).
  when defined(posix):
    var path = dir
    while path.len > 1 and not dirExists(path):
      path = parentDir(path)
    var s: Statvfs
    if statvfs(cstring(path), s) == 0:
      return some(int64(s.f_bavail) * int64(s.f_frsize))
  none(int64)

proc realEnv*(): Env =
  ## The environment for real use: the network, the disk, and the child process that inflates zips.  The child is this
  ## program run again with `--inflate`, which `nch` handles before anything else; any other program that uses this must
  ## handle it too, or set `inflater` to nil (2026-11-30: a stand-alone program without it ran itself as its own child,
  ## again and again, until the machine ran out of memory).
  Env(
    fetcher: realFetcher(),
    freeBytes: realFreeBytes,
    inflater: inflateInChild(getAppFilename()),
  )

# --- fetching

func sourceDir*(dataDir: string, src: Source): string =
  ## Where the files of a source are kept: a directory of its own in the data directory.
  dataDir / src.name

proc fail(sink: Sink, src: Source, url, why: string): Option[string] =
  sink(DownloadEvent(kind: deFailed, source: src.name, url: url, why: why))
  none(string)

func isEmptyAnswer(src: Source, r: FetchResult): bool =
  ## Whether an answer with no body is a valid one, as the source says its server marks it.
  doAssert r.ok
  if src.emptyMark.isNone:
    return false
  let mark = src.emptyMark.get
  r.status == 204 or (name: mark.header, value: mark.value) in r.headers

proc checkContent(src: Source, arg: string, r: FetchResult): Option[string] =
  ## What is wrong with what came, if anything is: that it is not what was asked for.
  let body = r.body
  if body.len == 0:
    if isEmptyAnswer(src, r):
      return none(string)
    return some("the file is empty")
  case src.format.kind
  of fkPlain:
    none(string)
  of fkGzip:
    if isGzip(body):
      none(string)
    else:
      some("not a gzip file")
  of fkZip:
    let want = entryFor(src, arg).get
    try:
      let entries = listEntries(body)
      if want notin entries:
        return some("the zip has no " & want)
      if entries.must(want).size == 0:
        return some("the zip's " & want & " is empty")
    except ZipError as e:
      return some("not a zip file (" & e.msg & ")")
    none(string)

proc cachedPath*(dataDir: string, src: Source, arg = ""): Option[string] =
  ## The path of the source's file if the cache has it (there, and not empty); none if not, or the source is not kept.
  if src.keeping == skNotKept:
    return none(string)
  let path = sourceDir(dataDir, src) / fileFor(src, arg)
  try:
    if fileExists(path) and getFileSize(path) > 0:
      return some(path)
  except OSError:
    discard

proc fetchBody(
    env: Env, sink: Sink, dataDir: string, src: Source, arg: string, room: bool
): Option[string] =
  ## What the server gives for the source, checked (its size, what it is); none if it could not be had (a failed event
  ## says why).  With `room`, the disk must have room for it and what is made from it.
  let url = urlFor(src, arg)
  sink(
    DownloadEvent(
      kind: deStarting,
      source: src.name,
      url: url,
      reason: whyFor(src, arg),
      wanted: labelFor(src, arg),
    )
  )
  # the size, and the room
  let announced = env.fetcher.head(url)
  if announced.isSome and announced.get > src.maxBytes:
    return fail(
      sink,
      src,
      url,
      "the file is " & $humanBytes(announced.get) & ", more than the " &
        $humanBytes(src.maxBytes) & " allowed",
    )
  if room:
    let size = if announced.isSome: announced.get else: src.maxBytes
    let need = size * spaceFactor + reserveBytes
    let free = env.freeBytes(dataDir)
    if free.isSome and free.get < need:
      return fail(
        sink,
        src,
        url,
        "not enough room on the disk: " & $humanBytes(need) &
          " wanted (the file, what is made from it and " & $humanBytes(reserveBytes) &
          " to spare), " & $humanBytes(free.get) & " free",
      )
  # the file
  let tick = proc(done, total: int64) {.closure, raises: [].} =
    sink(
      DownloadEvent(
        kind: deProgress,
        source: src.name,
        url: url,
        came: done,
        total: (if total > 0: some(total) else: announced),
      )
    )
  let r =
    if env.fetcher.getTelling != nil:
      tick(0, 0) # (the size the server announced goes with it)
      env.fetcher.getTelling(url, tick, src.maxBytes)
    else:
      env.fetcher.get(url)
  if not r.ok:
    return fail(sink, src, url, r.message)
  if int64(r.body.len) > src.maxBytes:
    return fail(
      sink,
      src,
      url,
      "the file is " & $humanBytes(int64(r.body.len)) & ", more than the " &
        $humanBytes(src.maxBytes) & " allowed",
    )
  let problem = checkContent(src, arg, r)
  if problem.isSome:
    return fail(sink, src, url, problem.get)
  some(r.body)

proc fetchSource*(
    env: Env, sink: Sink, dataDir: string, src: Source, arg = ""
): Option[string] =
  ## The path of the source's file in the cache: already there, or fetched now.  None if it could
  ## not be had (a failed event says why).  The source is one that is kept.
  doAssert src.emptyMark.isNone,
    "a kept file has something in it (an empty one is taken for one not in the cache)"
  let cached = cachedPath(dataDir, src, arg)
  if cached.isSome:
    return cached
  let path = sourceDir(dataDir, src) / fileFor(src, arg)
  let url = urlFor(src, arg)
  let body = fetchBody(env, sink, dataDir, src, arg, room = true)
  if body.isNone:
    return none(string)
  try:
    createDir(path.parentDir)
      # (the source's directory, or below it when the file's name has a directory: a terrain tile's)
    writeAtomic(path, body.get)
  except IOError, OSError:
    return
      fail(sink, src, url, "cannot write " & path & ": " & getCurrentExceptionMsg())
  sink(
    DownloadEvent(
      kind: deDownloaded,
      source: src.name,
      url: url,
      kept: some(path),
      size: int64(body.get.len),
    )
  )
  some(path)

proc fetchBytes*(
    env: Env, sink: Sink, dataDir: string, src: Source, arg = ""
): Option[string] =
  ## What the server gives for a source that is not kept, fetched now.  None if it could not be had (a failed event
  ## says why).
  doAssert src.keeping == skNotKept, "a source that is kept is fetched into the cache"
  result = fetchBody(env, sink, dataDir, src, arg, room = false)
  if result.isSome:
    sink(
      DownloadEvent(
        kind: deDownloaded,
        source: src.name,
        url: urlFor(src, arg),
        kept: none(string),
        size: int64(result.get.len),
      )
    )

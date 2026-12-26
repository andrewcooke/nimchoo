## `nch COMMAND`: serve a command's pages on localhost (127.0.0.1) and open the browser at one.  From here on the server
## runs `nch COMMAND --worker` for each page request, which makes them from the data as they are then (see handler.nim).
## Shared by the commands that have pages.
##
## **One server for every page.**  If a server of ours is already answering on the port (its `/status` says so, to the
## token in our header), the command opens its page there and returns, instead of starting another: so the first view
## (`nch map`, `nch plot`) stays running, in a terminal of its own or with `&`, and every later one returns at once.  A
## server from another build of nch (after `nimble prod`) is stopped, and the command serves in its place (the old one
## would serve the old pages); one for another database or user, or offline where this is not (or the other way), is
## refused.  `--stop` stops the server, from anywhere (`/stop`).
##
## **From the window** (`openPage`: a key of the summary's), which cannot serve as it goes on: a server is started apart
## from the terminal (`nch __serve PORT`, `serveAlone`), which stays for the later pages until `--stop`.

import std/[net, options, os, osproc, strformat, strutils]
import ../../../core/[extension, globals, line, logfile, markup]
import ../../library/args/args
import ../../library/ui/[interrupt, vocabulary]
import ../../library/version/version
import ../cache/cache
import ../db/store
import ./[handler, libraries, pages, request, server, token]
when defined(posix):
  import std/posix

{.push raises: [].}

const serveFlag* = "__serve"
  ## the word after `nch` that serves apart from the terminal (`serveAlone`)

type WebOptions* = object
  port*: int ## the port (0: any free one)
  start*: bool
    ## start the server (if none is running) and print the page's address, without opening the browser
  newToken*: bool ## make a new secret token (the old bookmarks stop working)

proc workerOptions(g: Globals): seq[string] =
  ## The global options the worker needs to look at the same data as this process, and to fetch nothing it would not.
  result = @["--db", resolveDbPath(g.dbPath)]
  if g.user.isSome:
    result.add @["--user", g.user.get]
  if g.offline:
    result.add "--no-network"

func serverIdentity(args: seq[string]): string =
  ## What a server says it is (`/status`): the build of nch on the first line, the options its workers get on the
  ## second.
  versionString & "\n" & args.join(" ")

when declared(SslError):
  # (what the socket raises depends on the build: `SslError` exists, and is raised, when SSL is in it)
  {.
    pragma: socketRaises, raises: [OSError, IOError, TimeoutError, ValueError, SslError]
  .}
else:
  {.pragma: socketRaises, raises: [OSError, IOError, TimeoutError, ValueError].}

proc exchange(
    port: int, token, path: string
): Option[tuple[code: int, body: string]] {.socketRaises.} =
  ## (`ask` without the catching)
  var s = newSocket()
  defer:
    s.close()
  s.connect("127.0.0.1", Port(port), timeout = 1000)
  s.send(
    fmt"GET {path} HTTP/1.1" & "\r\n" & fmt"Host: 127.0.0.1:{port}" & "\r\n" &
      fmt"{tokenHeader}: {token}" & "\r\nConnection: close\r\n\r\n"
  )
  var text = ""
  while true:
    let piece = s.recv(4096, timeout = 2000)
    if piece.len == 0:
      break
    text.add piece
  let head = text.split("\r\n\r\n", maxsplit = 1)
  let status = head[0].splitLines()[0].splitWhitespace()
  if head.len < 2 or status.len < 2 or not status[0].startsWith("HTTP/"):
    return none(tuple[code: int, body: string])
  some((parseInt(status[1]), head[1]))

proc ask(
    port: int, token, path: string
): Option[tuple[code: int, body: string]] {.raises: [].} =
  ## Ask the server on 127.0.0.1:`port` for `path` (`/status`, `/stop`) with the token in our header; none if nothing
  ## answers there as an HTTP server would (no server, or not one that speaks to us).
  when declared(SslError):
    try:
      exchange(port, token, path)
    except OSError, IOError, TimeoutError, ValueError, SslError:
      none(tuple[code: int, body: string])
  else:
    try:
      exchange(port, token, path)
    except OSError, IOError, TimeoutError, ValueError:
      none(tuple[code: int, body: string])

proc runApart(command: seq[string]): bool =
  ## Start a program without waiting for it, and with nothing of ours: no input, its output dropped.  (The words are
  ## handed to the shell as arguments, not made part of a command line.)
  try:
    let p = startProcess(
      "/bin/sh",
      args = @["-c", "\"$@\" </dev/null >/dev/null 2>&1 &", "sh"] & command,
      options = {poParentStreams},
    )
    discard p.waitForExit # (the shell's, at once: what it started goes on)
    p.close()
    true
  except OSError, IOError, ValueError:
    false

proc openBrowser(url: string): bool =
  ## Ask the desktop to open `url`, without waiting for it and without its chatter.
  runApart(@["xdg-open", url])

func pageUrl(port: int, path, query, token: string): string =
  ## The address that opens a page (with the token once, which the server turns into a cookie).
  let q =
    if query.len > 0:
      query & "&"
    else:
      ""
  fmt"http://localhost:{port}/{path}?{q}token={token}"

proc showPage(g: Globals, url: string, start: bool) =
  ## Print the page's address and, unless only starting, open the browser at it.
  g.show(osOut, plain(url))
  try:
    stdout.flushFile()
    # (a program reading our output waits for this line)
  except IOError:
    discard
  if not start and not openBrowser(url):
    g.warn ~"could not open a browser; open the address above"

proc stopAndWait(port: int, token: string): Option[Line] =
  ## Ask the server of ours on the port to stop, and wait (up to 5 s) until it no longer answers; none when it has gone,
  ## else what went wrong.
  let r = ask(port, token, stopPath)
  if r.isNone or r.get.code != 200:
    return some(
      ~"the server on port {port}, from another build, could not be stopped: `fuser -k {port}/tcp`, then try again"
    )
  for _ in 0 ..< 50:
    if ask(port, token, statusPath).isNone:
      return none(Line)
    sleep(100)
  some(
    ~"the server on port {port} was asked to stop and still answers after 5 s: `fuser -k {port}/tcp`, then try again"
  )

type
  FoundKind = enum
    fkNone ## nothing answers on the port
    fkOurs ## a server of this build, looking at the same data
    fkOlder
      ## ... of another build (after `nimble prod`), which serves the pages of that one
    fkOther ## something else, or a server of ours looking at other data

  Found = object ## What is on a port.
    case kind: FoundKind
    of fkNone, fkOurs:
      discard
    of fkOlder:
      build: string
    of fkOther:
      why: Line ## why it cannot be used, and what to do

proc findServer(port: int, token, identity, name: string): Found =
  ## What is on the port, for a command `name` whose server would be `identity`.
  let running = ask(port, token, statusPath)
  if running.isNone:
    return Found(kind: fkNone)
  if running.get.code == 404:
    return Found(
      kind: fkOther,
      why: ~"a server from an older nch (before `--stop`) is running on port {port}: press Ctrl-C where it runs, or `fuser -k {port}/tcp`, then try again",
    )
  if running.get.code != 200:
    return Found(
      kind: fkOther,
      why: ~"something on port {port} answers but not to our token (a server started before `--new-token`?): press Ctrl-C where it runs, or `fuser -k {port}/tcp`, or use `--port N`",
    )
  let theirs = running.get.body.split('\n', maxsplit = 1)
  let mine = identity.split('\n', maxsplit = 1)
  if theirs.len < 2 or theirs[1] != mine[1]:
    let what =
      if theirs.len < 2:
        running.get.body
      else:
        theirs[1]
    return Found(
      kind: fkOther,
      why: ~"a server with other options ({what}: another database or user, or `--no-network`) is running on port {port}: `{name} --stop` it first, or use `--port N`",
    )
  if theirs[0] == mine[0]:
    Found(kind: fkOurs)
  else:
    Found(kind: fkOlder, build: theirs[0])

proc configOf(g: Globals, token, cacheDir, command: string): ServerConfig =
  ## What a server of ours serves, and how, as `command` started it.
  let args = workerOptions(g)
  ServerConfig(
    token: token,
    cacheDir: userDir(cacheDir),
    pages: g.extensions.get(webPagePoint),
    baseArgs: args,
    log: g.log,
    logCommand: command,
    identity: serverIdentity(args),
    policy: contentPolicy(libraries()),
  )

proc serveWeb*(
    g: Globals, command: string, o: WebOptions, cacheDir, path, query: string
): int =
  ## `cacheDir` is the cache directory: the token is kept there, and what is served is in its `user/` part.  If a server
  ## of ours answers on the port, open the page there and return; else serve until stopped (`--stop`, or Ctrl-C, which
  ## ends the process with status 130).  `path` is the address without its first slash ("map/climbs") and `query` what
  ## it says about the look of the page, e.g. "hourly=1" (empty: the defaults).
  let name = "nch " & command
  if o.port != 0:
    let known = loadToken(cacheDir, false)
    if not known.ok:
      return failure(g, name, known.problem)
    let found = findServer(o.port, known.token, serverIdentity(workerOptions(g)), name)
    if found.kind == fkOther:
      return failure(g, name, found.why)
    if found.kind != fkNone and o.newToken:
      return failure(
        g,
        name,
        ~"a server is running on port {o.port}: `{name} --stop` it before making a new token",
      )
    case found.kind
    of fkOurs:
      showPage(g, pageUrl(o.port, path, query, known.token), o.start)
      if o.start:
        g.show(osErr, ~"(the server was already running, on port {o.port})")
      return exitOk
    of fkOlder:
      # (it is stopped, and this one serves)
      let stopped = stopAndWait(o.port, known.token)
      if stopped.isSome:
        return failure(g, name, stopped.get)
      g.show(
        osErr,
        ~"stopped the server on port {o.port}, which was from another build ({found.build}): this one serves from now on",
      )
    of fkNone, fkOther:
      discard
  let t = loadToken(cacheDir, o.newToken)
  if not t.ok:
    return failure(g, name, t.problem)
  let cfg = configOf(g, t.token, cacheDir, command)
  exitOnInterrupt()
  let ended = serveForever(
    cfg,
    getAppFilename(),
    o.port,
    proc(port: int) {.closure, raises: [].} =
      showPage(g, pageUrl(port, path, query, t.token), o.start)
      g.tell(
        osOut,
        ~"(the server stays running for the pages of `nch` in this terminal: Ctrl-C or `{name} --stop` stops it)",
      )
      g.log.log(lvInfo, command, leServed, fmt"listening on 127.0.0.1:{port}"),
  )
  case ended.kind
  of seAsked:
    g.log.log(lvInfo, command, leServed, "stopped (asked to)")
    exitOk
  of seCannotListen:
    failure(
      g,
      name,
      fmt"cannot listen on 127.0.0.1:{o.port}: {ended.why}" & (
        if o.port == defaultPort: " (another program has the port? try `--port N`)"
        else: ""
      ),
    )
  of seFailed:
    failure(g, name, ~"the server stopped: {ended.why}")

proc serveAlone*(g: Globals, args: seq[string]): int =
  ## Entry point for `nch __serve PORT` (`serveFlag`: run by `openPage`, never typed): serve every page until asked to
  ## stop, in a session of its own, so that neither Ctrl-C nor the end of the terminal it was started from stops it.
  ## What goes wrong is in the log: nobody reads what it says.
  proc problem(why: string): int =
    g.log.log(lvError, serveFlag, leFailed, why)
    exitFailure

  var port = 0
  if args.len != 1 or not parseIntIn(args[0], 1, 65535, port):
    return problem("a port is needed")
  let dir = cacheDir()
  if dir.isNone:
    return problem(noCacheDir)
  let t = loadToken(dir.get, false)
  if not t.ok:
    return problem(t.problem)
  when defined(posix):
    discard setsid()
  let ended = serveForever(
    configOf(g, t.token, dir.get, serveFlag),
    getAppFilename(),
    port,
    proc(port: int) {.closure, raises: [].} =
      g.log.log(lvInfo, serveFlag, leServed, fmt"listening on 127.0.0.1:{port}"),
  )
  case ended.kind
  of seAsked:
    g.log.log(lvInfo, serveFlag, leServed, "stopped (asked to)")
    exitOk
  of seCannotListen:
    problem(fmt"cannot listen on 127.0.0.1:{port}: {ended.why}")
  of seFailed:
    problem("the server stopped: " & ended.why)

proc openPage*(
    g: Globals, command, path, query: string, port = defaultPort, exe = getAppFilename()
): Option[Line] =
  ## Open the browser at a page of `nch command`, from a program that goes on (the window): nothing is printed, and if
  ## no server of ours is on the port one is started (`exe`, this program: `serveAlone`), which stays when this program
  ## ends, until `--stop`.  Why not, if it cannot be.
  let name = "nch " & command
  let dir = cacheDir()
  if dir.isNone:
    return some(plain(noCacheDir))
  try:
    makeCacheDirs(dir.get)
  except IOError, OSError:
    return some(~"cannot write to {dir.get}")
  let t = loadToken(dir.get, false)
  if not t.ok:
    return some(plain(t.problem))
  let options = workerOptions(g)
  let identity = serverIdentity(options)
  var found = findServer(port, t.token, identity, name)
  if found.kind == fkOlder:
    let stopped = stopAndWait(port, t.token)
    if stopped.isSome:
      return stopped
    found = Found(kind: fkNone)
  if found.kind == fkNone:
    if not fileExists(exe):
      return
        some(~"`nch` was built again since this one started: quit, and start it again")
    if not runApart(@[exe] & options & @[serveFlag, $port]):
      return some(~"the server could not be started")
    for _ in 0 ..< 100:
      found = findServer(port, t.token, identity, name)
      if found.kind != fkNone:
        break
      sleep(50)
  case found.kind
  of fkOurs:
    if openBrowser(pageUrl(port, path, query, t.token)):
      none(Line)
    else:
      some(~"could not open a browser")
  of fkOther:
    some(found.why)
  of fkNone, fkOlder:
    some(~"the server did not start (see `nch log`)")

proc stopWeb*(g: Globals, command: string, port: int, cacheDir: string): int =
  ## `--stop`: ask the server of ours on the port to stop.
  let name = "nch " & command
  let known = loadToken(cacheDir, false)
  if not known.ok:
    return failure(g, name, known.problem)
  let r = ask(port, known.token, stopPath)
  if r.isNone:
    g.done(~"found no server to stop on port {port}")
    exitOk
  elif r.get.code == 404:
    failure(
      g,
      name,
      ~"the server on port {port} is from an nch that cannot be stopped this way (before `--stop`): press Ctrl-C where it runs, or `fuser -k {port}/tcp`",
    )
  elif r.get.code != 200:
    failure(
      g,
      name,
      ~"the server on port {port} does not answer to our token (it was started before `--new-token`?): press Ctrl-C where it runs, or `fuser -k {port}/tcp`",
    )
  else:
    g.done(~"stopped the server on port {port}")
    exitOk

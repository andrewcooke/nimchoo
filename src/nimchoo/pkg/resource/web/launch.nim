## `nch COMMAND`: open a page of a command in the browser, served on localhost (127.0.0.1).  The server runs `nch
## COMMAND --worker` for each page request, which makes them from the data as they are then (see handler.nim).  Shared
## by the commands that have pages.
##
## **One server for every page, in the background.**  A command makes sure that there is a server, opens its page there
## and returns.  If one of ours is already answering on the port (its `/status` says so, to the token in our header) it
## is that one; else the command starts it, detached from the terminal (`child/detached`), and waits until it listens,
## or says why it does not.  What happens to it later is in the log.  A server from another build of nch (after `nimble
## prod`) is stopped, and another takes its place (the old one would serve the old pages); one for another database or
## user, or offline where this is not (or the other way), is refused.  `--stop` stops the server (`/stop`).

import std/[net, options, os, strformat, strutils]
import ../../../core/[extension, globals, line, logfile, markup, theme]
import ../../library/child/detached
import ../../library/ui/vocabulary
import ../../library/version/version
import ../cache/cache
import ../db/store
import ./[handler, libraries, request, server, token]

{.push raises: [].}

type WebOptions* = object
  port*: int ## the port (0: any free one)
  start*: bool
    ## start the server (if none is running) and print the page's address, without opening the browser
  newToken*: bool ## make a new secret token (the old bookmarks stop working)

proc workerOptions*(g: Globals): seq[string] =
  ## The global options the worker needs to look at the same data as this process, to fetch nothing it would not, and to
  ## be in the theme that `--theme` chose (one chosen in another way is chosen again for each page, so that it may be
  ## another by then).  Exported for its test.
  result = @["--db", resolveDbPath(g.dbPath)]
  if g.user.isSome:
    result.add @["--user", g.user.get]
  if g.offline:
    result.add "--no-network"
  if g.theme.origin == themeOption:
    result.add @[themeOption, g.theme.name]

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

func pageUrl(port: int, command, token: string): string =
  ## The address that opens a page (with the token once, which the server turns into a cookie).
  fmt"http://localhost:{port}/{command}?token={token}"

proc showPage(g: Globals, url: string, start: bool) =
  ## Print the page's address and, unless only starting, open the browser at it.
  g.show(osOut, plain(url))
  try:
    stdout.flushFile()
    # (a program reading our output waits for this line)
  except IOError:
    discard
  if not start and not runDetached("xdg-open", [url]):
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
      why: ~"a server from an older nch (before `--stop`) is running on port {port}: `fuser -k {port}/tcp`, then try again",
    )
  if running.get.code != 200:
    return Found(
      kind: fkOther,
      why: ~"something on port {port} answers but not to our token (a server started before `--new-token`?): `fuser -k {port}/tcp`, or use `--port N`",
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
      why: ~"a server with other options ({what}: another database, user or theme, or `--no-network`) is running on port {port}: `{name} --stop` it first, or use `--port N`",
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
    database: resolveDbPath(g.dbPath),
    identity: serverIdentity(args),
    policy: contentPolicy(libraries()),
  )

const listening = "listening on " ## what a server says once it is, then the port

proc startServer(
    g: Globals, command: string, port: int, token, cacheDir: string
): tuple[port: int, problem: Option[string]] =
  ## Start the server in the background, and wait until it listens: the port it has (0: any free one), or why it does
  ## not.
  let said = detached(
    proc(say: Say) =
      let ended = serveForever(
        configOf(g, token, cacheDir, command),
        getAppFilename(),
        port,
        proc(port: int) {.closure, raises: [].} =
          g.log.log(lvInfo, command, leServed, fmt"listening on 127.0.0.1:{port}")
          say(listening & $port),
      )
      case ended.kind
      of seAsked:
        g.log.log(lvInfo, command, leServed, "stopped (asked to)")
      of seCannotListen:
        say(fmt"cannot listen on 127.0.0.1:{port}: {ended.why}")
      of seFailed:
        g.log.log(lvError, command, leFailed, "the server stopped: " & ended.why)
  )
  if said.isNone:
    return (0, some("the server ended before it listened"))
  if not said.get.startsWith(listening):
    return (0, said)
  try:
    (parseInt(said.get[listening.len .. ^1]), none(string))
  except ValueError:
    raiseAssert "the server says its port"

proc serveWeb*(g: Globals, command: string, o: WebOptions, cacheDir: string): int =
  ## Open a page, starting the server if none of ours answers on the port.  `cacheDir` is the cache directory: the
  ## token is kept there, and what is served is in its `user/` part.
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
      showPage(g, pageUrl(o.port, command, known.token), o.start)
      if o.start:
        g.show(osErr, ~"(the server was already running, on port {o.port})")
      return exitOk
    of fkOlder:
      # (it is stopped, and another takes its place)
      let stopped = stopAndWait(o.port, known.token)
      if stopped.isSome:
        return failure(g, name, stopped.get)
      g.show(
        osErr,
        ~"stopped the server on port {o.port}, which was from another build ({found.build})",
      )
    of fkNone, fkOther:
      discard
  let t = loadToken(cacheDir, o.newToken)
  if not t.ok:
    return failure(g, name, t.problem)
  let started = startServer(g, command, o.port, t.token, cacheDir)
  if started.problem.isSome:
    return failure(
      g,
      name,
      started.problem.get & (
        if o.port == defaultPort: " (another program has the port? try `--port N`)"
        else: ""
      ),
    )
  showPage(g, pageUrl(started.port, command, t.token), o.start)
  g.tell(
    osOut,
    ~"(the server goes on in the background, for the pages of `nch`: `{name} --stop` stops it)",
  )
  exitOk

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
      ~"the server on port {port} is from an nch that cannot be stopped this way (before `--stop`): `fuser -k {port}/tcp`",
    )
  elif r.get.code != 200:
    failure(
      g,
      name,
      ~"the server on port {port} does not answer to our token (it was started before `--new-token`?): `fuser -k {port}/tcp`",
    )
  else:
    g.done(~"stopped the server on port {port}")
    exitOk

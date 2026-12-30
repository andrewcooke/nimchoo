## What the local web server answers.  Everything it decides is here, as functions from a
## request to a reply, in two steps round the one slow thing, the running of the worker
## (`nch COMMAND --worker`): `begin` decides (and for a page says which worker to run),
## `finish` makes the reply from what the worker said.  The server (server.nim) runs the
## worker in between without stopping the other requests; `handle` runs the two steps one
## after the other with a runner it is given, so that tests need neither a socket nor a
## subprocess.
##
## A request must (1) be a GET, (2) have our own address in its Host header, (3) carry the token, in the cookie, or once
## in the URL (then the cookie is set and the browser is sent on to the same address without it).  Then it is a page
## (`/map`, `/plot/ff`: the worker makes the page and it is sent; `?data=NAME`, or `?frame=NAME`, instead makes data
## that the page fetches: every request makes them again, so a page shows the data as they are) or a file of the cache
## directory (`/files/NAME`).  Anything else is "not found".
##
## A page can wait for the data to change: `/changed?since=STAMP` is answered when the database file is not as it was
## (`stampOf`), or after a while (`server.nextStamp`), without a worker; the page then asks for what it needs to know.
##
## Two addresses are for `nch` itself, never for a page: `/status` (what the server is: `ServerConfig.identity`, so that
## a later `nch map` can open its page here instead of starting another server) and `/stop`.  They need the token in a
## header of their own (`X-Nch-Token`), which a browser never sends, so a web page that has the cookie cannot stop the
## server or read what it is.

import std/[json, options, os, sequtils, strformat, strutils, times, uri]
import ../../../core/logfile
import ../cache/cache
import ./[pages, request]

{.push raises: [].}

type
  WorkerResult* = object
    stdout*, stderr*: string
    code*: int

  WorkerRunner* = proc(args: seq[string]): WorkerResult {.closure, raises: [].}
    ## (a blocking one: for tests and `handle`; the server's is asynchronous)

  ServerConfig* = object
    token*: string
    cacheDir*: string
    pages*: seq[WebPage]
      ## the commands it may run for a page (the packages offer them: `webPagePoint`)
    baseArgs*: seq[string] ## the options before the command (--db ..., --user ...)
    log*: Log
    logCommand*: string
    policy*: string
      ## the Content-Security-Policy of every reply (`libraries.contentPolicy`)
    database*: string ## the file the workers look at
    identity*: string
      ## what the server is, as `/status` says it: the build of nch and the options its workers get (`serverIdentity`)

  Incoming* = object
    meth*, target*, host*, cookie*: string
    token*: string ## the `X-Nch-Token` header ("" if none)

  StepKind* = enum
    skReply ## the reply is made
    skWorker ## a page, or its data, that a worker has to make first
    skChange ## to be answered when the database has changed

  Step* = object ## What `begin` made of a request.
    case kind*: StepKind
    of skReply:
      reply*: Reply
    of skChange:
      since*: string ## what the database was (`stampOf`); "": nothing is known of it
    of skWorker:
      args*: seq[string]
        ## the arguments of the worker (the same arguments give the same page)
      route: Route

  Reply* = object
    code*: int
    headers*: seq[(string, string)]
    body*: string
    stop*: bool ## the server stops once this is sent (`/stop`)
    why*: string
      ## of a failure (5xx) whose body is not the reason as text (a page): the reason, for the log (`conclude`)

const
  htmlType = "text/html; charset=utf-8"
  textType = "text/plain; charset=utf-8"
  maxWarnings = 20 ## the most lines of what the worker said that go to the page

func withSecurity(r: Reply, policy: string): Reply =
  ## Headers for every reply: what the page may load (`policy`, made from the libraries file:
  ## `libraries.contentPolicy`), and no guessing of content types.
  result = r
  result.headers.add ("Content-Security-Policy", policy)
  result.headers.add ("X-Content-Type-Options", "nosniff")
  result.headers.add ("Cache-Control", "no-cache")

func reply*(code: int, body: string, contentType = textType): Reply =
  ## A reply of `code` with `body` (plain text unless said).
  Reply(code: code, headers: @[("Content-Type", contentType)], body: body)

proc cacheReply(cfg: ServerConfig, name: string): Reply =
  ## A file of the cache directory, as its kind is served (`cache.userFiles`); not found unless the name is of one this
  ## program makes, and is there.
  let kind = userFileOf(name)
  if kind.isNone:
    return reply(404, "not found")
  try:
    reply(200, readFile(cfg.cacheDir / name), userFiles[kind.get].mediaType)
  except IOError:
    reply(404, "not found")

converter toStep(r: Reply): Step =
  ## (so that a reply that needs nothing more can be returned as it is)
  Step(kind: skReply, reply: r)

proc page(cfg: ServerConfig, route: Route, r: WorkerResult): Reply =
  ## What the worker made and named first: a page, or the data a page asked for (a map's frame: GeoJSON), from the
  ## cache.
  if r.code != 0:
    let said = r.stderr.strip
    let why = (if said.len > 0: said else: "nch " & route.command & " failed")
    result = reply(
      500,
      "<!DOCTYPE html><meta charset=\"utf-8\"><title>nch</title><pre>" & htmlEscape(why) &
        "</pre>",
      htmlType,
    )
    result.why = why
    return
  # (the path, then what the worker said of what it made: `web/view.runView`)
  let lines = r.stdout.splitLines.filterIt(it.len > 0)
  if lines.len == 0:
    return reply(500, "nch " & route.command & " made no page")
  let name = extractFilename(lines[0])
  if parentDir(lines[0]) != cfg.cacheDir or userFileOf(name).isNone:
    return reply(
      500,
      "nch " & route.command & " named a file that is not a page or data of the cache",
    )
  result = cacheReply(cfg, name)
  if lines.len > 1:
    var said = lines[1 .. ^1]
    if said.len > maxWarnings:
      # (a header has a limit: the rest are for `--file`, which says them all)
      let more = said.len - maxWarnings + 1
      said.setLen(maxWarnings - 1)
      said.add fmt"... and {more} more (`nch {route.command} --file` says them all)"
    result.headers.add (warningsHeader, encodeUrl($(%said), usePlus = false))

proc answer(cfg: ServerConfig, port: int, req: Incoming): Step =
  if req.meth != "GET":
    return reply(405, "method not allowed")
  if not hostAllowed(req.host, port):
    return reply(403, "forbidden")
  let target = parseTarget(req.target)
  if target.isNone:
    return reply(400, "bad request")
  let t = target.get
  if t.path == statusPath or t.path == stopPath:
    # (for `nch` itself: the token in its own header, never the cookie of a page)
    if not sameToken(req.token, cfg.token):
      return reply(403, "forbidden")
    if t.path == statusPath:
      return reply(200, cfg.identity)
    var r = reply(200, "stopping\n")
    r.stop = true
    return r
  let given = t.query.queryValue(tokenParam)
  if given.isSome:
    # the address that `nch ...` opens: set the cookie, and go on without the token
    if not sameToken(given.get, cfg.token):
      return reply(403, "forbidden")
    return Reply(
      code: 302,
      headers: @[
        (
          "Set-Cookie",
          cookieName & "=" & cfg.token & "; HttpOnly; SameSite=Strict; Path=/; Max-Age=" &
            $cookieMaxAge,
        ),
        ("Location", t.withoutParam(tokenParam)),
      ],
    )
  if not sameToken(cookieValue(req.cookie, cookieName), cfg.token):
    return reply(403, "forbidden: open the address that an `nch` view printed\n")
  if t.path == changedPath:
    let since = t.query.queryValue(sinceParam).get("")
    if not isStamp(since):
      return reply(404, "not found")
    return Step(kind: skChange, since: since)
  let route = route(t, cfg.pages)
  if route.isNone:
    return reply(404, "not found")
  if route.get.isFile:
    return cacheReply(cfg, route.get.fileName)
  Step(
    kind: skWorker,
    args: cfg.baseArgs & @[route.get.command, "--worker"] & route.get.args,
    route: route.get,
  )

proc conclude(cfg: ServerConfig, req: Incoming, raw: Reply): Reply =
  ## The reply with the security headers, and a line in the log (never the token).
  result = withSecurity(raw, cfg.policy)
  let shown = block:
    let t = parseTarget(req.target)
    if t.isSome:
      t.get.withoutParam(tokenParam)
    else:
      "(unreadable)"
  let line = req.meth & " " & shown & " " & $result.code
  if result.code == 403 or result.code == 400 or result.code == 405:
    cfg.log.log(lvWarn, $cfg.logCommand, leDenied, line)
  elif result.code >= 500:
    let why = (if raw.why.len > 0: raw.why else: raw.body).strip.splitLines
    cfg.log.log(
      lvError,
      $cfg.logCommand,
      leFailed,
      line & (if why.len > 0 and why[0].len > 0: ": " & why[0]
      else: ""),
    )
  else:
    cfg.log.log(lvInfo, $cfg.logCommand, leServed, line)

proc failed*(cfg: ServerConfig, req: Incoming, why: string): Reply =
  ## The reply to a request that went wrong in the server itself (a worker that could not be started), concluded as
  ## every other.
  conclude(cfg, req, reply(500, why))

proc begin*(cfg: ServerConfig, port: int, req: Incoming): Step =
  ## Decide what to do with a request: answer it, or say which worker has to run for it.
  answer(cfg, port, req)

proc stampOf*(database: string): string =
  ## What the database file is now, as text that is another once anything is written to it: when it and its log of what
  ## is not yet in it (`-wal`) were written, and their sizes; "" if there is none.
  for path in [database, database & "-wal"]:
    try:
      let info = getFileInfo(path)
      if path == database or info.size > 0:
        let t = info.lastWriteTime
        result.add fmt"{t.toUnix}.{t.nanosecond}-{info.size}-"
    except OSError:
      if path == database:
        return ""

proc changed*(cfg: ServerConfig, stamp: string): Reply =
  ## The reply to a page that waited for a change: what the database is.  (Not in the log: a page always waits.)
  withSecurity(reply(200, stamp), cfg.policy)

proc answered*(cfg: ServerConfig, req: Incoming, step: Step): Reply =
  ## The reply of a step that did not need a worker.
  doAssert step.kind == skReply, "a step with no reply yet"
  conclude(cfg, req, step.reply)

proc finish*(cfg: ServerConfig, req: Incoming, step: Step, r: WorkerResult): Reply =
  ## The reply of a step that needed a worker, given what the worker did.
  doAssert step.kind == skWorker, "a step that needs no worker"
  conclude(cfg, req, page(cfg, step.route, r))

proc handle*(cfg: ServerConfig, port: int, req: Incoming, run: WorkerRunner): Reply =
  ## The reply to a request, running the worker (if there is one) with `run`, and waiting for nothing.
  let step = begin(cfg, port, req)
  case step.kind
  of skWorker:
    finish(cfg, req, step, run(step.args))
  of skChange:
    changed(cfg, stampOf(cfg.database))
  of skReply:
    answered(cfg, req, step)

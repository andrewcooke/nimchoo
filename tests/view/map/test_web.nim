## `nch map` (which serves the page) as a real program: started as a subprocess on a fixture database,
## on any free port, and asked for things over plain HTTP.  Needs a built ./build/nch-test (the
## `test` task builds it); without one these tests are skipped.

import std/[httpclient, net, options, os, osproc, streams, strtabs, strutils, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/child/detached
import nimchoo/pkg/resource/db/[importing, statement]
import nimchoo/pkg/resource/web/[handler, server]
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/env
when defined(posix):
  import std/posix

let dir = getTempDir() / "nch-test-web"
let exe = getCurrentDir() / "build" / "nch-test"
  # (built by the `test` task, like the tests: see nimchoo.nimble)

type Web = object
  db, cache: string
  url, base, token: string

proc fixture(name: string, selected = true): tuple[db, cache: string] =
  ## A database with two activities that have routes, selected (or not).
  removeDir(dir / name)
  result = (dir / name / "x.db", dir / name / "cache")
  let s =
    openSession(result.db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  for (tag, route) in [
    ("a", "MULTILINESTRING((-9.14 38.72, -9.10 38.75, -9.00 38.80))"),
    ("b", "MULTILINESTRING((2.35 48.85, 2.40 48.90))"),
  ]:
    s.db.execute(
      "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :sha256, 0)",
      userId = s.userId,
      name = tag,
      sha256 = tag,
    )
    let f = s.db.scalar(int64, "select max(id) from file")
    s.db.execute(
      "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) values (:fileId, 0, 1000, 1100, 1000, 1100)",
      fileId = f,
    )
    let a = s.db.scalar(int64, "select max(id) from activity")
    s.db.execute(
      "insert into route(activity_id, geom) values (:activityId, GeomFromText(:wkt, 4326))",
      activityId = a,
      wkt = route,
    )
    if selected:
      s.db.execute(
        "insert into activity_selection(user_id, activity_id, n) values (:userId, :activityId, (select count(*) from activity_selection where user_id = :userId))",
        userId = s.userId,
        activityId = a,
      )

proc environment(cache: string): StringTableRef =
  result = newStringTable()
  for k, v in envPairs():
    result[k] = v
  result["NCH_CACHE"] = cache
  result["NCH_LOG"] = "" # (no log)

proc ran(cache: string, args: seq[string]): tuple[said: string, code: int] =
  ## What the program says, and its exit status.  (It is read to the end of its output: a server that kept the output of
  ## the command that started it would hold this up.)
  let p = startProcess(
    exe, args = args, env = environment(cache), options = {poStdErrToStdOut}
  )
  result.said = p.outputStream.readAll()
  result.code = p.waitForExit(20_000)
  p.close()

proc start(
    db, cache: string, extra: seq[string] = @[], port = "0"
): tuple[web: Web, output: string, code: int] =
  ## Start the server (not opening a browser, on any free port, offline): the address it prints, if it starts, what the
  ## command says and its status.
  let (said, code) =
    ran(cache, @["--db", db, "--no-network", "map", "--start", "--port", port] & extra)
  result = (Web(db: db, cache: cache), said, code)
  for line in said.splitLines:
    if line.startsWith("http://"):
      result.web.url = line
      result.web.base = line[0 ..< line.find("/map")]
      result.web.token = line[line.find("token=") + 6 .. ^1]

func port(w: Web): string =
  w.base.split(':')[^1]

proc stop(w: Web): int =
  ## `--stop`, and its exit status.
  ran(w.cache, @["--db", w.db, "map", "--stop", "--port", w.port]).code

proc client(cookie = "", host = ""): HttpClient =
  result = newHttpClient(maxRedirects = 0, timeout = 10_000)
  if cookie.len > 0:
    result.headers = newHttpHeaders({"Cookie": "nch=" & cookie})
  if host.len > 0:
    result.headers = newHttpHeaders({"Host": host, "Cookie": "nch=" & cookie})

proc sent(w: Web, path: string): Socket =
  ## A connection on which `path` has been asked for, and the reply not read.
  result = newSocket()
  result.connect("localhost", Port(parseInt(w.port)))
  result.send(
    "GET " & path & " HTTP/1.1\r\nHost: localhost:" & w.port & "\r\nCookie: nch=" &
      w.token & "\r\nConnection: close\r\n\r\n"
  )

template requireBuilt() =
  ## The real program is needed: `nimble test` builds it (as `build/nch-test`); a run without it fails, and says so,
  ## rather than passing these tests by skipping them.
  checkpoint exe & " is missing: `nimble test` builds it"
  require fileExists(exe)

when defined(posix):
  proc resetAfterSending(w: Web, path: string) =
    ## Ask for `path` and, before the reply, drop the connection with a reset (SO_LINGER 0): the browser that closed its
    ## tab.
    let s = w.sent(path)
    var l = Tlinger(l_onoff: 1, l_linger: 0)
    discard setsockopt(s.getFd, SOL_SOCKET, SO_LINGER, addr l, SockLen(sizeof(l)))
    s.close()

suite "nch map: a real server":
  test "the address, the cookie, the page, the data":
    requireBuilt()
    let f = fixture("flow")
    let (w, output, code) = start(f.db, f.cache)
    check w.url.len > 0
    check output.contains("http://localhost:")
    check code == 0 and output.contains("in the background")
    check w.url.contains("/map?token=")
    check w.token.len == 32
    # the printed address: the token is traded for a cookie
    let c = client()
    let r1 = c.request(w.url)
    check r1.code == Http302
    check ($r1.headers["Set-Cookie"]).startsWith(
      "nch=" & w.token & "; HttpOnly; SameSite=Strict; Path=/; Max-Age="
    )
    let pinned = $r1.headers["Location"]
    check pinned == "/map"
    # with the cookie: the page, which fetches its data
    let withCookie = client(w.token)
    let page = withCookie.request(w.base & pinned)
    check page.code == Http200
    let html = page.body
    check html.contains("leaflet@1.9.4")
    check html.contains("const page = {")
    let data = withCookie.request(w.base & "/map?data=path")
    check data.code == Http200
    check ($data.headers["Content-Type"]).startsWith("text/csv")
    check withCookie.request(w.base & "/map?data=nonesuch").code == Http500
      # (the worker says there is no such data)
    check dirExists(f.cache / "user") and dirExists(f.cache / "system")
    check fileExists(f.cache / "server-token")
      # (the token is at the top, not in what is served)
    check withCookie.request(w.base & "/files/server-token").code == Http404
    check w.stop() == 0

  test "a connection reset before the reply (a closed tab) does not stop the server":
    requireBuilt()
    when defined(posix):
      let f = fixture("reset")
      let (w, _, _) = start(f.db, f.cache)
      check w.url.len > 0
      for k in 1 .. 3:
        # (the data need a worker, so the reply is made after the connection has gone)
        w.resetAfterSending("/map?data=path")
      sleep(1500)
      let c = client(w.token)
      check c.request(w.base & "/map?data=path").code == Http200
      check c.request(w.base & "/map").code == Http200
      check w.stop() == 0
    else:
      skip()
  test "a page waits for a change without holding up the rest, and then finds the selection another":
    requireBuilt()
    let f = fixture("changed")
    let (w, _, _) = start(f.db, f.cache)
    check w.url.len > 0
    let c = client(w.token)
    let before = c.request(w.base & "/changed").body
    let mark = c.request(w.base & "/map?data=selection").body
    check before.len > 0 and mark.len > 2
    check c.request(w.base & "/map").body.contains(mark) # (the page knows its own)
    let waiting = w.sent("/changed?since=" & before)
    check c.request(w.base & "/map?data=selection").body == mark
    let s = openSession(f.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("delete from activity_selection where activity_id = 1")
    s.close()
    check waiting.recvLine(timeout = 10_000).contains("200")
    waiting.close()
    check c.request(w.base & "/changed?since=" & before).body != before
    let less = c.request(w.base & "/map?data=selection").body
    check less != mark
    # (the same numbers selected in a database made at another time)
    let made =
      openSession(f.db, allFragments, access = allAccess, extensions = extensions)
    made.db.execute("update fragment set applied_epoch = applied_epoch - 5")
    made.close()
    check c.request(w.base & "/map?data=selection").body != less
    check w.stop() == 0

  test "data asked for during an import come when it has ended":
    requireBuilt()
    let f = fixture("import")
    let (w, _, _) = start(f.db, f.cache)
    check w.url.len > 0
    let running = startImport(f.db)
    require running.isSome
    let waiting = w.sent("/map?data=path")
    expect TimeoutError:
      discard waiting.recvLine(timeout = 800)
    running.get.finish()
    check waiting.recvLine(timeout = 10_000).contains("200")
    waiting.close()
    check w.stop() == 0

  test "without the token or with the wrong Host: forbidden":
    requireBuilt()
    let f = fixture("forbidden")
    let (w, _, _) = start(f.db, f.cache)
    check w.url.len > 0
    check client().request(w.base & "/map").code == Http403
    check client("0".repeat(32)).request(w.base & "/map").code == Http403
    check client().request(w.base & "/map?token=" & "0".repeat(32)).code == Http403
    check client(w.token, host = "evil.example:" & w.base.split(':')[^1])
      .request(w.base & "/map").code == Http403
    check client(w.token, host = "127.0.0.1:1").request(w.base & "/map").code == Http403
    check w.stop() == 0

  test "nothing else is served":
    requireBuilt()
    let f = fixture("nothing")
    let (w, _, _) = start(f.db, f.cache)
    check w.url.len > 0
    let c = client(w.token)
    for path in [
      "/", "/destroy", "/import?x=1", "/list?save=1", "/map?worker=1",
      "/map?db=/etc/passwd", "/map?selection=AB", "/map?state=ab12cd",
      "/map?layers=heat", "/map/a/b", "/map/activities", "/map?frame=heat",
      "/server-token", "/files/server-token", "/files/map-page.html",
    ]:
      check c.request(w.base & path).code == Http404
    check c.request(w.base & "/map", httpMethod = HttpPost, body = "x").code in
      [Http405, Http411]
    check w.stop() == 0

  test "the token is kept in a file only you can read, and kept between runs":
    requireBuilt()
    let f = fixture("token")
    let (w1, _, _) = start(f.db, f.cache)
    check w1.stop() == 0
    when defined(posix):
      check getFilePermissions(f.cache / "server-token") == {fpUserRead, fpUserWrite}
    check readFile(f.cache / "server-token").strip == w1.token
    let (w2, _, _) = start(f.db, f.cache)
    check w2.token == w1.token
    check w2.stop() == 0
    let (w3, _, _) = start(f.db, f.cache, @["--new-token"])
    check w3.token.len == 32 and w3.token != w1.token
    check readFile(f.cache / "server-token").strip == w3.token
    check w3.stop() == 0

  test "an old cookie stops working after --new-token":
    requireBuilt()
    let f = fixture("renew")
    let (w1, _, _) = start(f.db, f.cache)
    check client(w1.token).request(w1.base & "/map").code == Http200
    check w1.stop() == 0
    let (w2, _, _) = start(f.db, f.cache, @["--new-token"])
    check client(w1.token).request(w2.base & "/map").code == Http403
    check client(w2.token).request(w2.base & "/map").code == Http200
    check w2.stop() == 0

  test "nothing to show: it says so in the terminal and does not start, which is no failure":
    requireBuilt()
    let f = fixture("empty", selected = false)
    let (w, output, code) = start(f.db, f.cache)
    check w.url == ""
    check code == 0
    check output.contains("the selection of activities is empty")

  test "a second command on the server's port opens its page there and returns: one server for every page":
    requireBuilt()
    let f = fixture("second")
    let (w, _, _) = start(f.db, f.cache)
    check w.url.len > 0
    let (_, said, code) = start(f.db, f.cache, port = w.port)
    check code == 0
    check said.contains(w.base & "/map?token=")
    check said.contains("already running")
    check client(w.token).request(w.base & "/map?data=path").code == Http200
      # (the first server makes the data the page asks for)
    check w.stop() == 0

  test "a server of another build is stopped and this one takes its place; one that looks at other data is refused":
    requireBuilt()
    let f = fixture("older")
    let (w, _, _) = start(f.db, f.cache)
    check w.url.len > 0 and w.stop() == 0 # (there is a token now)
    proc older(db: string): string =
      ## Start a server that says it is of another build, for the database: its port.
      let said = detached(
        proc(say: Say) =
          discard serveForever(
            ServerConfig(
              token: w.token,
              cacheDir: f.cache / "user",
              database: db,
              identity: "nch 0.0 (old)\n--db " & db & " --no-network",
            ),
            exe,
            0,
            proc(port: int) =
              say($port),
          )
      )
      said.get("")

    let port = older(f.db)
    require port.len > 0
    let (now, said, code) = start(f.db, f.cache, port = port)
    check code == 0 and now.port == port
    check said.contains("stopped the server on port " & port) and
      said.contains("nch 0.0 (old)")
    check client(now.token).request(now.base & "/map").code == Http200
      # (the old one has no pages)
    check now.stop() == 0

    let elsewhere = older(dir / "older" / "another.db")
    require elsewhere.len > 0
    let refused = start(f.db, f.cache, port = elsewhere)
    check refused.code == 1
    check refused.output.splitWhitespace.join(" ").contains("another database")
      # (as wrapped)
    check ran(f.cache, @["--db", f.db, "map", "--stop", "--port", elsewhere]).code == 0

  test "--stop stops the server, from another command; with none running it says so":
    requireBuilt()
    let f = fixture("stop")
    let (w, _, _) = start(f.db, f.cache)
    let args = @["--db", f.db, "map", "--stop", "--port", w.port]
    let first = ran(f.cache, args)
    check first.code == 0 and first.said.contains(
      "stopped the server on port " & w.port
    )
    let again = ran(f.cache, args)
    check again.code == 0 and
      again.said.contains("done: found no server to stop on port " & w.port)

  test "a page cannot ask the server what it is or stop it: those need the token in a header of their own":
    requireBuilt()
    let f = fixture("control")
    let (w, _, _) = start(f.db, f.cache)
    check client(w.token).request(w.base & "/stop").code == Http403
      # (the cookie is not enough)
    check client(w.token).request(w.base & "/status").code == Http403
    var c = newHttpClient(maxRedirects = 0, timeout = 10_000)
    c.headers = newHttpHeaders({"X-Nch-Token": w.token})
    let r = c.request(w.base & "/status")
    check r.code == Http200 and r.body.contains("nch ") and r.body.contains(f.db)
    check r.body.contains("--no-network")
      # (its workers are offline as it is: they never fetch what it would not)
    check w.stop() == 0

  test "a port held by another program: it says so and does not start":
    requireBuilt()
    let f = fixture("taken")
    let other = newSocket()
    other.setSockOpt(OptReuseAddr, true)
    other.bindAddr(Port(0), "127.0.0.1")
    other.listen()
    let port = $int(other.getLocalAddr()[1])
    let (_, said, code) = start(f.db, f.cache, port = port)
    check code == 1
    other.close()
    check said.contains("cannot listen on 127.0.0.1:" & port)

import std/[json, os, sequtils, strformat, strutils, unittest, uri]
import nimchoo/core/logfile
import nimchoo/pkg/resource/web/[handler, libraries, pages, request]
import ../../support/webpages

const
  token = "0123456789abcdef0123456789abcdef"
  port = 62466
  stem = "map-routes-climbs"

let dir = getTempDir() / "nch-test-serve-handler"

type Fake = ref object
  calls: seq[seq[string]]
  result: WorkerResult

proc runner(f: Fake): WorkerRunner =
  result = proc(args: seq[string]): WorkerResult {.closure, raises: [].} =
    f.calls.add args
    f.result

proc setup(
    name: string, withLog = false
): tuple[cfg: ServerConfig, fake: Fake, cache: string] =
  let cache = dir / name / "cache"
  removeDir(dir / name)
  createDir(cache)
  writeFile(cache / (stem & ".html"), "<html>the page</html>")
  writeFile(
    cache / (stem & ".geojson"), "{\"type\":\"FeatureCollection\",\"features\":[]}"
  )
  let fake = Fake(result: WorkerResult(stdout: cache / (stem & ".html") & "\n"))
  var cfg = ServerConfig(
    token: token,
    cacheDir: cache,
    pages: testPages,
    baseArgs: @["--db", "/x/y.db"],
    logCommand: "map",
    policy: contentPolicy(parseLibraries(librariesBundle.data)),
  )
  if withLog:
    cfg.log = openLog(dir / name / "nch.log")
  (cfg, fake, cache)

proc handle(
    s: tuple[cfg: ServerConfig, fake: Fake, cache: string], port: int, req: Incoming
): Reply =
  ## (the fake worker runs where the server would run a real one)
  handle(s.cfg, port, req, runner(s.fake))

func get(
    target: string, cookie = "nch=" & token, host = "127.0.0.1:" & $port
): Incoming =
  Incoming(meth: "GET", target: target, host: host, cookie: cookie)

func header(r: Reply, name: string): string =
  for (k, v) in r.headers:
    if k == name:
      return v

suite "serve handler: a page waiting for a change":
  test "it is answered by what the database is, without a worker, for the cookie only":
    let s = setup("changed")
    var cfg = s.cfg
    cfg.database = s.cache / "x.db"
    check stampOf(cfg.database) == ""
    writeFile(cfg.database, "1")
    let before = stampOf(cfg.database)
    check isStamp(before) and before.len > 0
    check begin(cfg, port, get("/changed")).since == ""
    let step = begin(cfg, port, get("/changed?since=" & before))
    check step.kind == skChange and step.since == before
    check handle(cfg, port, get("/changed"), runner(s.fake)).body == before
    writeFile(cfg.database & "-wal", "more")
    check stampOf(cfg.database) != before
    check handle(cfg, port, get("/changed", cookie = ""), runner(s.fake)).code == 403
    check handle(cfg, port, get("/changed?since=../x"), runner(s.fake)).code == 404
    check s.fake.calls.len == 0

suite "serve handler: who may ask":
  test "no token, no cookie: forbidden, and it says what to do":
    let s = setup("none")
    let r = handle(s, port, get("/map", cookie = ""))
    check r.code == 403
    check r.body.contains("an `nch` view printed")
    check s.fake.calls.len == 0 # (nothing was run)
  test "a wrong cookie is as good as none":
    let s = setup("wrongcookie")
    check handle(s, port, get("/map", cookie = "nch=" & "f".repeat(32))).code == 403
    check handle(s, port, get("/map", cookie = "other=" & token)).code == 403
    check s.fake.calls.len == 0
  test "the Host header must be ours, even with the right token":
    let s = setup("host")
    for host in [
      "", "evil.example", "127.0.0.1", "127.0.0.1:1234", "evil.example:62466"
    ]:
      check handle(s, port, get("/map", host = host)).code == 403
    check s.fake.calls.len == 0
  test "only GET":
    let s = setup("method")
    for m in ["POST", "PUT", "DELETE", "HEAD", "OPTIONS", "get"]:
      var req = get("/map")
      req.meth = m
      check handle(s, port, req).code == 405
    check s.fake.calls.len == 0
  test "an unreadable address is a bad request":
    let s = setup("bad")
    check handle(s, port, get("/a b")).code == 400
    check handle(s, port, get("//evil.example/x")).code == 400
  test "the token in the address: the cookie is set and the browser goes on without it":
    let s = setup("token")
    let r = handle(s, port, get("/map?token=" & token & "&data=heat", cookie = ""))
    check r.code == 302
    check r.header("Location") == "/map?data=heat"
    let c = r.header("Set-Cookie")
    check c ==
      "nch=" & token & "; HttpOnly; SameSite=Strict; Path=/; Max-Age=" & $cookieMaxAge
    check s.fake.calls.len == 0 # (nothing run until the cookie is back)
    check r.body == ""
  test "the token alone":
    let s = setup("tokenonly")
    check handle(s, port, get("/map?token=" & token, cookie = "")).header("Location") ==
      "/map"
  test "a wrong token in the address: forbidden, no cookie":
    let s = setup("wrongtoken")
    let r = handle(s, port, get("/map?token=" & "0".repeat(32), cookie = ""))
    check r.code == 403 and r.header("Set-Cookie") == ""
    check handle(s, port, get("/map?token=", cookie = "")).code == 403

suite "serve handler: pages":
  test "the worker is asked, with the base options, and the page it makes is sent":
    let s = setup("page")
    let r = handle(s, port, get("/map?data=heat"))
    check r.code == 200
    check r.body == "<html>the page</html>"
    check r.header("Content-Type") == "text/html; charset=utf-8"
    check s.fake.calls == @[@["--db", "/x/y.db", "map", "--worker", "--data", "heat"]]
  test "no options: the worker is asked for the defaults, and its page is sent (nothing is pinned)":
    let s = setup("plain")
    let r = handle(s, port, get("/map"))
    check r.code == 200 and r.body == "<html>the page</html>"
    check s.fake.calls == @[@["--db", "/x/y.db", "map", "--worker"]]
  test "the worker failing: its message, as text, not markup":
    let s = setup("fails")
    s.fake.result = WorkerResult(
      code: 1, stderr: "nch map: the selection is empty <script>x</script>\n"
    )
    let r = handle(s, port, get("/map?data=heat"))
    check r.code == 500
    check r.body.contains("the selection is empty &lt;script&gt;x&lt;/script&gt;")
    check not r.body.contains("<script>")
    s.fake.result = WorkerResult(code: 1)
    check handle(s, port, get("/map?data=heat")).body.contains("nch map failed")
  test "a worker that names something else than a page or the data of the cache is not believed":
    let s = setup("liar")
    for named in [
      "",
      "\n",
      "/etc/passwd\n",
      s.cache / "x.txt\n",
      "/tmp/" & stem & ".html\n",
      s.cache / ".." / stem & ".html\n",
    ]:
      s.fake.result = WorkerResult(stdout: named)
      check handle(s, port, get("/map?data=heat")).code == 500
  test "a frame's data: the worker names a GeoJSON file of the cache, and it is sent as GeoJSON":
    let s = setup("frame")
    writeFile(
      s.cache / "map-heat.geojson", "{\"type\":\"FeatureCollection\",\"features\":[]}"
    )
    s.fake.result = WorkerResult(stdout: s.cache / "map-heat.geojson\n")
    let r = handle(s, port, get("/map?data=heat"))
    check r.code == 200 and r.body.contains("FeatureCollection")
    check r.header("Content-Type") == "application/geo+json"
  test "what the worker said of the data (the lines after the path) goes with it, in a header the page reads":
    let s = setup("warned")
    s.fake.result = WorkerResult(
      stdout:
        s.cache / (stem & ".geojson") &
        "\nnone of the 3 activities has a route (no positions in the files)\nrun `nch climbs` — ñ\n"
    )
    let r = handle(s, port, get("/map?data=heat"))
    check r.code == 200
    let said = r.header(warningsHeader)
    check said.allIt(it.ord < 128) # (a header is ASCII)
    check parseJson(decodeUrl(said, decodePlus = false)).to(seq[string]) ==
      @[
        "none of the 3 activities has a route (no positions in the files)",
        "run `nch climbs` — ñ",
      ]
    s.fake.result = WorkerResult(stdout: s.cache / (stem & ".geojson") & "\n")
    check handle(s, port, get("/map?data=heat")).header(warningsHeader) == ""
    var many = s.cache / (stem & ".geojson") & "\n"
    for k in 1 .. 50:
      many.add fmt"warning {k}" & "\n"
    s.fake.result = WorkerResult(stdout: many)
    let capped = parseJson(
        decodeUrl(
          handle(s, port, get("/map?data=heat")).header(warningsHeader),
          decodePlus = false,
        )
      )
      .to(seq[string])
    check capped.len == 20 and capped[18] == "warning 19" and
      capped[19] == "... and 31 more (`nch map --file` says them all)"
  test "a page that is not there is not found":
    let s = setup("gone")
    removeFile(s.cache / (stem & ".html"))
    check handle(s, port, get("/map?data=heat")).code == 404
  test "no other command is run, and no other option":
    let s = setup("allow")
    for bad in [
      "/", "/import", "/destroy?x=1", "/list?save=1", "/map?worker=1", "/map?db=/etc/x",
      "/map?selection=AB", "/map?state=ab12cd", "/map?style=cells", "/map/x/y", "/Map",
      "/heatmap", "/log",
    ]:
      check handle(s, port, get(bad)).code == 404
    check s.fake.calls.len == 0

suite "serve handler: the second command":
  test "plot: a frame is made again for each request, and its CSV is served as text/csv":
    let s = setup("plot")
    let csv = "plot-ff-form-to-2018-09-05"
    writeFile(s.cache / (csv & ".csv"), "time,series,value\n")
    s.fake.result = WorkerResult(stdout: s.cache / (csv & ".csv") & "\n")
    let r = handle(s, port, get("/plot/ff?days=..2018-09-05&frame=form"))
    check r.code == 200 and r.header("Content-Type") == "text/csv; charset=utf-8"
    check r.body == "time,series,value\n"
    check s.fake.calls[^1] ==
      @[
        "--db", "/x/y.db", "plot", "--worker", "ff", "--days", "..2018-09-05",
        "--frame", "form",
      ]

suite "serve handler: files":
  test "a file of the cache, with its type":
    let s = setup("files")
    let g = handle(s, port, get("/files/" & stem & ".geojson"))
    check g.code == 200 and g.header("Content-Type") == "application/geo+json"
    check g.body.contains("FeatureCollection")
    let h = handle(s, port, get("/files/" & stem & ".html"))
    check h.code == 200 and h.header("Content-Type") == "text/html; charset=utf-8"
    check s.fake.calls.len == 0
  test "not there, or not a cache name: not found":
    let s = setup("nofile")
    writeFile(s.cache.parentDir / "secret.geojson", "secret")
    for bad in [
      "/files/missing.geojson",
      "/files/../secret.geojson",
      "/files/%2e%2e%2fsecret.geojson",
      "/files/%2e%2e/secret.geojson",
      "/files/x.txt",
      "/files/",
      "/files/a/b.geojson",
      "/files/" & stem & ".geojson?x=1",
    ]:
      let r = handle(s, port, get(bad))
      check r.code == 404
      check not r.body.contains("secret")
  test "the token file is never served":
    let s = setup("tokenfile")
    writeFile(s.cache / "server-token", token)
    check handle(s, port, get("/files/server-token")).code == 404
    check handle(s, port, get("/files/server-token.html")).code == 404

suite "serve handler: every reply":
  test "carries the security headers, whatever it is":
    let s = setup("headers")
    for req in [
      get("/map?data=heat"),
      get("/map", cookie = ""),
      get("/nope"),
      get("/files/" & stem & ".geojson"),
      get("/a b"),
      get("/map", host = "evil"),
    ]:
      let r = handle(s, port, req)
      check r.header("X-Content-Type-Options") == "nosniff"
      check r.header("Cache-Control") == "no-cache"
      let p = r.header("Content-Security-Policy")
      check p.contains("default-src 'none'") and p.contains("connect-src 'self'")
      check p.contains("https://unpkg.com") and
        p.contains("https://tile.openstreetmap.org")
      check p.contains("frame-ancestors 'none'")
  test "nothing in the policy allows other places":
    let p =
      handle(setup("policy"), port, get("/nope")).header("Content-Security-Policy")
    check p.count("http") == 4 # unpkg twice, unpkg for images, the tiles
    check not p.contains("*")

suite "serve handler: the log":
  test "what was served and what was refused, never the token":
    let s = setup("log", withLog = true)
    discard handle(s, port, get("/map?token=" & token & "&data=heat", cookie = ""))
    discard handle(s, port, get("/map?data=heat"))
    discard handle(s, port, get("/map", cookie = ""))
    discard handle(s, port, get("/nope"))
    let text = readFile(s.cache.parentDir / "nch.log")
    check text.contains("map       served     GET /map?data=heat 302") # the token step
    check text.contains("served     GET /map?data=heat 200")
    check text.contains("WARN  map       denied     GET /map 403")
    check text.contains("served     GET /nope 404")
    check not text.contains(token)
  test "a failure is logged as one, with its reason: the worker's, or the server's own":
    let s = setup("failurelog", withLog = true)
    s.fake.result = WorkerResult(code: 1, stderr: "nch map: database is locked\nmore\n")
    discard handle(s, port, get("/map?data=heat"))
    let r = failed(s.cfg, get("/map?data=routes"), "cannot start the worker")
    let text = readFile(s.cache.parentDir / "nch.log")
    check text.contains(
      "ERROR map       failed     GET /map?data=heat 500: nch map: database is locked"
    )
    check not text.contains("more")
    check text.contains(
      "ERROR map       failed     GET /map?data=routes 500: cannot start the worker"
    )
    check r.code == 500 and r.header("X-Content-Type-Options") == "nosniff" and
      r.header("Content-Security-Policy").len > 0

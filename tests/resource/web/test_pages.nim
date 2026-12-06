import ../../support/rooms
import std/[json, options, os, sequtils, strutils, unittest]
import nimchoo/pkg/library/args/[args, usage]
import nimchoo/core/globals
import nimchoo/pkg/resource/cache/cache
import nimchoo/pkg/resource/web/pages
import nimchoo/pkg/resource/web/request
import nimchoo/pkg/resource/web/webopts
import ../../support/styles

let dir = getTempDir() / "nch-test-pages"

suite "serve pages: the shared helpers":
  test "text is escaped for a page":
    check htmlEscape("<b>\"a\" & b</b>") == "&lt;b&gt;&quot;a&quot; &amp; b&lt;/b&gt;"
    check htmlEscape("plain") == "plain"

type Holder = object
  help: bool
  web: WebArgs

func `==`(p: Problem, said: string): bool =
  (if p.isSome: p.get.plainText else: "") == said

suite "serve web options: shared by the commands":
  let spec = Spec[Holder](opts: webOptions(Holder, web, "the chart", "the CSV file"))
  test "each option is taken, with its value":
    var h = Holder(web: WebArgs())
    check parseOptions(@["--start", "--port", "0", "--new-token"], spec, h) == ""
    check h.web.start and h.web.newToken and h.web.port == some(0)
    check parseOptions(@["--file", "--worker"], spec, h) == ""
    check h.web.file and h.web.worker
    check parseOptions(@["--web"], spec, h) == "unexpected option `--web`"
      # (it is the default now)
    check parseOptions(@["--other"], spec, h) == "unexpected option `--other`"
      # (not ours)
  test "bad ports":
    for bad in [@["--port"], @["--port", "x"], @["--port", "-1"], @["--port", "65536"]]:
      var h = Holder(web: WebArgs())
      check parseOptions(bad, spec, h).isSome
  let modal = Spec[Holder](
    modes: webModes("", file = "", worker = ""),
    opts: webOptions(Holder, web, "the chart", "the CSV file"),
  )
  func finishH(mode: WebKind, h: Holder): Parsed[WebMode] =
    webParams(mode, h.web)

  proc asked(args: varargs[string]): Parsed[WebMode] =
    parseModes(@args, modal, Holder(web: WebArgs()), finishH)

  test "what the options ask for, or what is wrong with the combination":
    check asked().params.kind == wkServe # (the page is the default)
    check asked("--file").params.kind == wkFile
    check asked("--worker").params.kind == wkWorker
    check asked("--file", "--worker").problem ==
      "`--file` and `--worker` cannot be used together"
    for opt in [@["--start"], @["--new-token"], @["--port", "0"]]:
      check asked(@["--file"] & opt).problem.contains("does not go with `--file`")
    let m = asked("--start", "--port", "0").params
    check m.kind == wkServe and m.start and m.port == 0 and not m.newToken
    let stop = asked("--stop", "--port", "8")
    check stop.params.kind == wkStop and stop.params.stopPort == 8
    check "0 means any free port" in asked("--stop", "--port", "0").problem
    check asked("--stop", "--start").problem == "`--start` does not go with `--stop`"
  test "--port is refused with --file whatever the number: not given is not the default port":
    for port in [$defaultPort, "62466", "0"]:
      check asked("--file", "--port", port).problem.contains(
        "does not go with `--file`"
      )
    check asked().params.port == defaultPort
  test "the options describe themselves":
    let docs = spec.docs
    for o in ["--file", "--worker", "--port", "--start", "--new-token"]:
      check docs.anyIt(it.names == @[o] and it.help.len > 0)
    let text = optionLines(docs, 100).plainText.splitWhitespace.join(" ")
    for o in ["the chart", "CSV file", $defaultPort]:
      check o in text

suite "serve pages: the failures every page command says the same way":
  test "no cache directory is one message, naming every variable that is read":
    for name in ["NCH_CACHE", "XDG_CACHE_HOME", "HOME"]:
      check name in noCacheDir
  test "a page that cannot be made or written is a failure of the command":
    let g = Globals(offline: true)
    check templateFailure(g, "nch map", "no value for x (line 3)") == exitFailure
    check cannotWrite(g, "nch ff", "/nowhere") == exitFailure

suite "serve pages: JSON in a script":
  test "nothing in a value can end the script or open a comment, and the JSON reads the same":
    let j = %*{"name": "a</script><!--<script>b", "n": 1}
    let text = scriptJson($j)
    check "<" notin text
    check parseJson(text) == j

## What every view does with its web options (`web/view`): the worker makes the page, or the data asked for; a file is
## prepared for first (which may write), then made in a transaction that only reads, and written; a failure is reported.

import std/[options, os, unittest]
import nimchoo/core/[errors, globals, line]
import nimchoo/pkg/resource/cache/cache
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/resource/web/[view, webopts]
import nimchoo/pkg/spine/user/session
import ../../support/[env, testglobals]

let dir = getTempDir() / "nch-test-view"

proc fresh(name: string): Globals =
  removeDir(dir / name)
  createDir(dir / name)
  testGlobals(dir / name / "x.db")

type Text = proc(st: Session): string {.closure, raises: [StoreError, TemplateError].}

proc viewOf(text: Text): View =
  ## A view whose page, and whose data "heat", are the text.
  View(
    command: "map",
    prepare: proc(
        st: Session, tables: seq[string]
    ): seq[Line] {.raises: [StoreError].} =
      discard,
    page: ViewFile(name: "page", kind: ufHtml, text: text),
    data: @[ViewFile(name: "heat", kind: ufCsv, tables: @["user"], text: text)],
  )

let worker = WebMode(kind: wkWorker)

suite "a view, as its web options ask":
  setup:
    putEnv("NCH_CACHE", dir / "cache")
    removeDir(dir / "cache")
  teardown:
    useTestCache()

  test "the worker makes the page, or the data asked for, each in its file; there may be no such data":
    let g = fresh("run")
    var v = viewOf(
      proc(st: Session): string =
        "1,2"
    )
    let user = userDir(dir / "cache")
    check runView(g, worker, v) == exitOk and readFile(user / "map-page.html") == "1,2"
    v.asked = some("heat")
    check runView(g, worker, v) == exitOk and readFile(user / "map-heat.csv") == "1,2"
    v.part = some("5f2a")
    check runView(g, worker, v) == exitOk and fileExists(user / "map-heat-5f2a.csv")
    v.asked = some("cold")
    check runView(g, worker, v) == exitFailure

  test "a file is prepared for, by the tables it reads, then made":
    let g = fresh("made")
    var order: seq[string]
    var v = viewOf(
      proc(st: Session): string {.raises: [StoreError].} =
        order.add "make"
        $st.db.scalar(int, "select count(*) from user")
    )
    v.asked = some("heat")
    v.prepare = proc(
        st: Session, tables: seq[string]
    ): seq[Line] {.raises: [StoreError].} =
      order.add tables
      @[plain("a warning")]
    check runView(g, worker, v) == exitOk and order == @["user", "make"]

  test "one that writes to the database is refused (only what prepares it may); a bad template is a failure too":
    let g = fresh("writes")
    let writes = viewOf(
      proc(st: Session): string {.raises: [StoreError].} =
        st.db.execute("insert into user(name) values ('x')")
    )
    check runView(g, worker, writes) == exitFailure
    let bad = viewOf(
      proc(st: Session): string {.raises: [TemplateError].} =
        raiseTemplate("no value for x")
    )
    check runView(g, worker, bad) == exitFailure
    check not fileExists(userDir(dir / "cache") / "map-page.html")

  test "a place that cannot be written to is a failure":
    let g = fresh("nowhere")
    createDir(userDir(dir / "cache") / "map-page.html") # (a directory in its place)
    let v = viewOf(
      proc(st: Session): string =
        "1"
    )
    check runView(g, worker, v) == exitFailure

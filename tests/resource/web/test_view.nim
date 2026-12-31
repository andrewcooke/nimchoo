## What every view does with its web options (`web/view`): a file is prepared for first (which may write), then made in
## a transaction that only reads, and written; a failure is reported.

import std/[options, os, unittest]
import nimchoo/core/[errors, globals, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/resource/web/[view, webopts]
import nimchoo/pkg/spine/user/session
import ../../support/[styles, testglobals]

let dir = getTempDir() / "nch-test-view"

proc fresh(name: string): Globals =
  removeDir(dir / name)
  createDir(dir / name)
  testGlobals(dir / name / "x.db")

proc unprepared(st: Session): seq[Line] {.raises: [StoreError].} =
  discard

suite "a view's file":
  test "it is prepared, then made and written, and what is to be said of it kept":
    let g = fresh("made")
    var order: seq[string]
    let made = makeFile(
      g,
      "map",
      dir / "made" / "map-x.csv",
      proc(st: Session): seq[Line] {.closure, raises: [StoreError].} =
        order.add "prepare"
        @[plain("a warning")],
      proc(st: Session): string {.closure, raises: [StoreError].} =
        order.add "make"
        discard st.db.scalar(int, "select count(*) from user")
        "1,2",
    )
    check made.status == exitOk and order == @["prepare", "make"]
    check made.path == dir / "made" / "map-x.csv" and readFile(made.path) == "1,2"
    check made.warnings.texts == @["a warning"]
  test "one that writes to the database is refused (only what prepares it may), and the failure reported":
    let g = fresh("writes")
    let made = makeFile(
      g,
      "map",
      dir / "writes" / "map-x.csv",
      unprepared,
      proc(st: Session): string {.closure, raises: [StoreError].} =
        st.db.execute("insert into user(name) values ('x')"),
    )
    check made.status == exitFailure and not fileExists(dir / "writes" / "map-x.csv")
  test "a place that cannot be written to is a failure":
    let g = fresh("nowhere")
    writeFile(dir / "nowhere" / "file", "")
    let made = makeFile(
      g,
      "map",
      dir / "nowhere" / "file" / "map-x.csv",
      unprepared,
      proc(st: Session): string {.closure, raises: [StoreError].} =
        "1",
    )
    check made.status == exitFailure

suite "a view, as its web options ask":
  test "the worker makes the page, or the data asked for":
    let g = fresh("run")
    var called: seq[string]
    var v = View(
      command: "map",
      nothing: proc(): Option[int] {.closure, raises: [].} =
        called.add "nothing"
        none(int),
      page: proc(d: string): Made {.closure, raises: [].} =
        called.add "page"
        Made(),
      data: proc(name, d: string): Made {.closure, raises: [].} =
        called.add "data " & name
        Made(),
    )
    check runView(g, WebMode(kind: wkWorker), v) == exitOk
    v.asked = some("heat")
    check runView(g, WebMode(kind: wkWorker), v) == exitOk
    check called == @["page", "data heat"]

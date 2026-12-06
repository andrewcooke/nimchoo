## What every view does with its frames (`web/view.makeFrameFiles`): each frame's `prepare` first (it may write), then the
## frame in a transaction that only reads, its file written, what it says collected; a failure is reported.

import std/[options, os, unittest]
import nimchoo/core/[errors, globals, line]
import nimchoo/pkg/resource/cache/cache
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/resource/web/[view, webopts]
import ../../support/[styles, testglobals]

let dir = getTempDir() / "nch-test-view"

proc fresh(name: string): Globals =
  removeDir(dir / name)
  createDir(dir / name)
  testGlobals(dir / name / "x.db")

suite "a view's frames":
  test "each is prepared, then made and written; what they say is kept, in order":
    let g = fresh("made")
    var order: seq[string]
    let made = makeFrameFiles(
      g,
      "map",
      dir / "made",
      @["a", "b"],
      proc(st: Session, f: string): seq[Line] {.closure, raises: [StoreError].} =
        order.add "prepare " & f
        @[plain("prepared " & f)],
      proc(st: Session, f: string): Written {.closure, raises: [StoreError].} =
        order.add "make " & f
        discard st.db.scalar(int, "select count(*) from user")
        Written(
          stem: "map-x-" & f,
          kind: ufGeojson,
          text: "{}",
          notes: @[plain("note " & f)],
          warnings: @[plain("warning " & f)],
        ),
    )
    check made.status == exitOk
    check order == @["prepare a", "make a", "prepare b", "make b"]
    check made.paths ==
      @[dir / "made" / "map-x-a.geojson", dir / "made" / "map-x-b.geojson"]
    check readFile(made.paths[0]) == "{}"
    check made.warnings.texts == @["prepared a", "warning a", "prepared b", "warning b"]
    check made.notes.texts == @["note a", "note b"]
  test "a frame that writes is refused (only its prepare may), and the failure is reported":
    let g = fresh("writes")
    let made = makeFrameFiles(
      g,
      "map",
      dir / "writes",
      @["a"],
      proc(st: Session, f: string): seq[Line] {.closure, raises: [StoreError].} =
        @[],
      proc(st: Session, f: string): Written {.closure, raises: [StoreError].} =
        st.db.execute("insert into user(name) values ('x')")
        Written(stem: "map-x-a", kind: ufGeojson),
    )
    check made.status == exitFailure and made.paths.len == 0

suite "a view, as its web options ask":
  proc viewOf(called: ref seq[string], stop = false): View =
    View(
      command: "map",
      address: "map/x",
      nothing: proc(): Option[int] {.closure, raises: [].} =
        called[].add "nothing"
        (if stop: some(exitOk) else: none(int)),
      page: proc(d: string): Made {.closure, raises: [].} =
        called[].add "page"
        Made(),
      frame: proc(name, d: string): Made {.closure, raises: [].} =
        called[].add "frame " & name
        Made(),
      files: proc(d: string): Made {.closure, raises: [].} =
        called[].add "files"
        Made(),
    )

  test "--file makes the files, unless there is nothing to show; the worker makes the page or the frame asked for":
    let g = fresh("run")
    var called = new(seq[string])
    check runView(g, WebMode(kind: wkFile), viewOf(called)) == exitOk
    check called[] == @["nothing", "files"]
    called[] = @[]
    check runView(g, WebMode(kind: wkFile), viewOf(called, stop = true)) == exitOk
    check called[] == @["nothing"] # (an empty selection: said, and no files)
    called[] = @[]
    check runView(g, WebMode(kind: wkWorker), viewOf(called)) == exitOk
    check called[] == @["page"]
    called[] = @[]
    var v = viewOf(called)
    v.frameAsked = some("heat")
    check runView(g, WebMode(kind: wkWorker), v) == exitOk
    check called[] == @["frame heat"]

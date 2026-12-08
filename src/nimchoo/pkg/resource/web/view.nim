## What every view (`map`, `plot`) does with its web options, written once (E7 of the fourth review): `--stop` stops the
## server; serving checks that there is something to show and serves the page's address; the worker makes the page, or the
## data of one frame (which the page fetches); `--file` makes the files of the frames.  A view says how to make each, and
## makes the files of its frames with `makeFrameFiles`.

import std/options
import ../../../core/[errors, globals, line, markup]
import ../../library/atomic/atomic
import ../cache/cache
import ../db/store
import ../../spine/user/session
import ./[launch, pages, webopts]

{.push raises: [].}

type
  Made* = object
    ## What a view made: the files (in the order they are printed) and what is said after them; or the status of a failure
    ## (already reported).
    paths*: seq[string]
    notes*: seq[Line]
    warnings*: seq[Line]
      ## what the frames said of their data ("none of the 3 activities has a route"): on stderr with `--file`, and after the
      ## path for the worker, which the server passes to the page (`pages.warningsHeader`)
    status*: int

  View* = object ## How a view makes what is asked of it.
    command*: string ## "map"
    address*: string ## the page's, without its first slash: "map/activities"
    query*: string ## what the address says besides ("before=2026-11-01"): "" for nothing
    nothing*: proc(): Option[int] {.closure, raises: [].}
      ## before serving or `--file`: some status to stop with (an empty selection, said), or none to go on
    page*: proc(dir: string): Made {.closure, raises: [].}
      ## the worker: make the page in `dir` (the user part of the cache)
    frame*: proc(name, dir: string): Made {.closure, raises: [].}
      ## the worker: make the data of one frame in `dir`, which the page fetches
    files*: proc(dir: string): Made {.closure, raises: [].}
      ## `--file`: make the files of the frames in `dir` (and say what goes with them)
    frameAsked*: Option[string] ## the worker's `--frame`

type Written* = object ## A frame made, as the text of its file, and what it says.
  stem*: string ## what its file is named, without the extension: `map-activities-routes`
  kind*: UserFile ## `ufGeojson`
  text*: string
  notes*: seq[Line] ## said after the files with `--file`
  warnings*: seq[Line]

proc makeFrameFiles*[T](
    g: Globals,
    command, dir: string,
    frames: seq[T],
    prepare: proc(st: Session, f: T): seq[Line] {.closure, raises: [StoreError].},
    make: proc(st: Session, f: T): Written {.closure, raises: [StoreError].},
): Made =
  ## Make the file of each frame in `dir`, whatever was there, from the data as they are now: first what it needs written
  ## (`prepare`: for a view, the tasks its `needs` name, which say what to say of it), then the frame, in a transaction that only reads.  One transaction a frame:
  ## each is made from one state of the database, but the frames of a view need not be from the same one (they are made
  ## one after another, and nothing else is expected to write meanwhile: the author, 2026-12-01).  Reports problems.
  let name = "nch " & command
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return Made(status: failure(g, name, e.msg))
  try:
    for f in frames:
      result.warnings.add prepare(st, f)
      var made: Written
      st.reading:
        made = make(st, f)
      let path = cacheFile(dir, made.stem, made.kind)
      writeAtomic(path, made.text)
      result.paths.add path
      result.notes.add made.notes
      result.warnings.add made.warnings
  except StoreError as e:
    result = Made(status: failure(g, name, e.msg))
  except IOError, OSError:
    result = Made(status: cannotWrite(g, name, dir))
  finally:
    st.close()

proc runView*(g: Globals, mode: WebMode, v: View): int =
  ## Do what the web options ask, with the view's ways of making things; the exit status.
  let name = "nch " & v.command
  let dir = cacheDir()
  if dir.isNone:
    return failure(g, name, noCacheDir)
  try:
    makeCacheDirs(dir.get)
  except IOError, OSError:
    return cannotWrite(g, name, dir.get)
  case mode.kind
  of wkStop:
    stopWeb(g, v.command, mode.stopPort, dir.get)
  of wkServe:
    let stop = v.nothing()
    if stop.isSome:
      return stop.get
    serveWeb(
      g,
      v.command,
      WebOptions(port: mode.port, start: mode.start, newToken: mode.newToken),
      dir.get,
      v.address,
      v.query,
    )
  of wkWorker, wkFile:
    if mode.kind == wkFile:
      let stop = v.nothing()
      if stop.isSome:
        return stop.get
    let made =
      if mode.kind == wkFile:
        v.files(userDir(dir.get))
      elif v.frameAsked.isSome:
        v.frame(v.frameAsked.get, userDir(dir.get))
      else:
        v.page(userDir(dir.get))
    if made.status != exitOk:
      return made.status
    if mode.kind == wkFile:
      for w in made.warnings:
        g.warn w
    for path in made.paths:
      g.show(osOut, ~"<file {path}>")
    case mode.kind
    of wkFile:
      for note in made.notes:
        g.show(osOut, note)
    of wkWorker:
      # (the worker's output is what the server reads: the path, then each warning on a line of its own)
      for w in made.warnings:
        g.show(osOut, oneLine(w))
    of wkServe, wkStop:
      discard
    exitOk

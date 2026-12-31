## What every view with a page (`map`) does with its web options, written once: `--stop` stops the server; serving
## checks that there is something to show and serves the page's address; the worker makes the page, or data of it (which
## the page fetches).  A view says how to make each, the data with `makeFile`.

import std/[options, os]
import ../../../core/[errors, globals, line, markup]
import ../../library/atomic/atomic
import ../cache/cache
import ../db/store
import ../../spine/user/session
import ./[launch, pages, webopts]

{.push raises: [].}

type
  Made* = object
    ## What a view made: a file; or the status of a failure (already reported).
    path*: string
    warnings*: seq[Line]
      ## what is to be said of it ("the climbs are not up to date"): after the path, which the server passes to the page
      ## (`pages.warningsHeader`)
    status*: int

  View* = object ## How a view makes what is asked of it.
    command*: string ## "map", which is also the address of its page
    nothing*: proc(): Option[int] {.closure, raises: [].}
      ## before serving: some status to stop with (an empty selection, said), or none to go on
    page*: proc(dir: string): Made {.closure, raises: [].}
      ## the worker: make the page in `dir` (the user part of the cache)
    data*: proc(name, dir: string): Made {.closure, raises: [].}
      ## the worker: make the data of a name in `dir`, which the page fetches (the routes)
    asked*: Option[string] ## the name of the data asked of the worker

proc makeFile*(
    g: Globals,
    command, path: string,
    prepare: proc(st: Session): seq[Line] {.closure, raises: [StoreError].},
    make: proc(st: Session): string {.closure, raises: [StoreError].},
): Made =
  ## Make a file, whatever was there, from the data as they are now: first what it needs written (`prepare`: the work of
  ## the tables it reads, `upkeep/tasks`, and what to say of it), then its text, in a transaction that only reads.
  ## Reports problems.
  let name = "nch " & command
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return Made(status: failure(g, name, e.msg))
  try:
    result.warnings = prepare(st)
    var text: string
    st.reading:
      text = make(st)
    writeAtomic(path, text)
    result.path = path
  except StoreError as e:
    result = Made(status: failure(g, name, e.msg))
  except IOError, OSError:
    result = Made(status: cannotWrite(g, name, parentDir(path)))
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
    )
  of wkWorker:
    let made =
      if v.asked.isSome:
        v.data(v.asked.get, userDir(dir.get))
      else:
        v.page(userDir(dir.get))
    if made.status != exitOk:
      return made.status
    # (the worker's output is what the server reads: the path, then each warning on a line of its own)
    g.show(osOut, ~"<file {made.path}>")
    for w in made.warnings:
      g.show(osOut, oneLine(w))
    exitOk

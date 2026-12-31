## What every view with a page (`map`) does with its web options, written once: `--stop` stops the server; serving
## checks that there is something to show and serves the page's address; the worker makes the page, or data of it (which
## the page fetches).  A view says what files it has (`ViewFile`), and how the text of each is made.

import std/options
import ../../../core/[errors, globals, line, markup]
import ../../library/atomic/atomic
import ../cache/cache
import ../db/store
import ../../spine/user/session
import ./[launch, pages, webopts]

{.push raises: [].}

type
  ViewFile* = object
    ## A file that a view makes: its page, or data that the page fetches.
    name*: string ## "page"; what the page asks for the data by ("path")
    kind*: UserFile
    tables*: seq[string]
      ## the tables it reads, whose work is brought up to date first (`View.prepare`)
    text*: proc(st: Session): string {.closure, raises: [StoreError, TemplateError].}
      ## made from the data as they are now, in a transaction that only reads

  View* = object ## What a view has, for what is asked of it.
    command*: string ## "map", which is also the address of its page
    nothing*: proc(): Option[int] {.closure, raises: [].}
      ## before serving: some status to stop with (an empty selection, said), or none to go on
    prepare*: proc(st: Session, tables: seq[string]): seq[Line] {.
      closure, raises: [StoreError]
    .}
      ## do the work of the tables that is lacking (`upkeep/tasks`), and give what is to be said of it ("the climbs are
      ## not up to date")
    page*: ViewFile
    data*: seq[ViewFile]
    asked*: Option[string] ## the name of the data asked of the worker; none: the page
    part*: Option[string]
      ## what tells the files of what was asked from those of the whole, in their names (a hash of which things are
      ## ticked), so that two asked for at once are two files

proc make(g: Globals, v: View, f: ViewFile, dir: string): int =
  ## Make the file in `dir`, whatever was there, and say its path, then each warning on a line of its own: what the
  ## server reads of a worker, and passes to the page (`pages.warningsHeader`).  Reports problems; the exit status.
  let name = "nch " & v.command
  var stem = v.command & "-" & f.name
  if v.part.isSome:
    stem.add "-" & v.part.get
  let path = cacheFile(dir, stem, f.kind)
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, name, e.msg)
  try:
    let warnings = v.prepare(st, f.tables)
    var text: string
    st.reading:
      text = f.text(st)
    writeAtomic(path, text)
    g.show(osOut, ~"<file {path}>")
    for w in warnings:
      g.show(osOut, oneLine(w))
    exitOk
  except StoreError as e:
    failure(g, name, e.msg)
  except TemplateError as e:
    templateFailure(g, name, e.msg)
  except IOError, OSError:
    cannotWrite(g, name, dir)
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
    if v.asked.isNone:
      return make(g, v, v.page, userDir(dir.get))
    for f in v.data:
      if f.name == v.asked.get:
        return make(g, v, f, userDir(dir.get))
    failure(g, name, ~"the {v.command} has no data called '{v.asked.get}'")

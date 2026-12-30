## `nch map`: the selected activities on a map.  The map is a view: it says what it needs (`map/lines`, `lines.nim`),
## and the packages that know the activities give it.
##
## It is live: the page (`/map`, `map.html`) lists the activities selected when it is loaded, and fetches what it draws
## from the same address with `?data=NAME` (the worker with `--data`; `map-NAME.csv`), made from the data as they are.
## The page finds out by itself that something else has been selected, and loads itself again.
##
## `--file` makes the routes, as GeoJSON, for other programs (`map-routes.geojson`).

import std/[json, math, options, sequtils, sets, strutils, tables]
import ../../../core/[errors, extension, globals, line, markup]
import ../../library/args/[args, usage]
import ../../library/atomic/atomic
import ../../library/hashing/hashing
import ../../library/ui/style
import ../../resource/cache/cache
import ../../resource/db/store
import ../../resource/web/[pages, view]
import ../../spine/user/session
import ../../registry/subject/[subjects, views]
import ../../registry/upkeep/upkeep
import ./[lines, page, params]

{.push raises: [].}

const commandName* = "map" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch map`, described (for tab completion).
  mapSpec().argsDoc

const
  intro = @[
    ~"Show the selected activities on a map (see `nch activities --select`), with plots of their values along the way, compared at any place you click; `?` on the page lists what it does.  The climbs and segments that are selected can pick out the parts of the routes that are on them.  It serves the page on localhost and opens it in a browser (one server serves every page, and keeps running after the command returns: `--stop` stops it); with `--file` it makes a GeoJSON file of the routes in the cache directory instead, and prints where."
  ]
  notes = @[
    ~"The page follows the selection: select other activities, climbs or segments, and it shows them, keeping what you have set on it where that still means something."
  ]

proc usageText*(g: Globals, room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction and the options, wrapped to the room.
  usageOf(commandName, headOptions, mapSpec().argsDoc, room, intro, notes)

proc mapped(g: Globals): Subject =
  ## What the map is of.
  for s in g.extensions.get(subjectPoint):
    if s.name == mappedSubject:
      return s
  raiseAssert "no package manages the subject " & mappedSubject

proc thingsOf(
    st: Session, s: Subject, ticked: Option[seq[int64]]
): seq[int64] {.raises: [StoreError].} =
  ## The user's selection, or those of it that are ticked.
  result = s.selected(st)
  if ticked.isSome:
    let wanted = ticked.get.toHashSet
    result.keepItIf(it in wanted)
    if result.len == 0:
      raiseStore("the selection has changed: load the page again")

func fileStem(name: string, ticked = none(seq[int64])): string =
  ## What a file is named: `map-page`, `map-path` (data of it), `map-path-5f2a...` (of those ticked, by the hash
  ## of which they are: two asked for at once are two files).
  var parts = @[commandName, name]
  if ticked.isSome:
    parts.add sha256Hex(ticked.get.join("."))[0 ..< 16]
  parts.join("-")

proc linesOf(g: Globals, kind: LineKind): seq[MapLine] =
  ## What the packages give the map, of a kind.
  g.extensions.get(mapLinePoint).filterIt(it.kind == kind)

proc theLine(g: Globals, kind: LineKind): MapLine =
  ## The one there is of a kind that is not a value.
  let all = linesOf(g, kind)
  doAssert all.len == 1, "one package gives the map its " & $kind
  all[0]

proc makeFile(
    g: Globals,
    dir, name: string,
    kind: UserFile,
    tables: seq[string],
    ticked: Option[seq[int64]],
    make:
      proc(st: Session, things: seq[int64]): FileText {.closure, raises: [StoreError].},
): Made =
  ## Make a file of the activities (`makeFrameFiles`): `make` gives its text.
  makeFrameFiles(
    g,
    commandName,
    dir,
    @[name],
    proc(st: Session, name: string): seq[Line] {.raises: [StoreError].} =
      upkept(g, st, commandName, tables),
    proc(st: Session, name: string): Written {.raises: [StoreError].} =
      let made = make(st, thingsOf(st, mapped(g), ticked))
      Written(
        stem: fileStem(name, ticked),
        kind: kind,
        text: made.text,
        warnings: made.warnings,
      ),
  )

proc makeRoutes(g: Globals, dir: string): Made =
  ## `--file`: the routes.
  let routes = theLine(g, lnRoutes)
  makeFile(
    g,
    dir,
    routes.name,
    ufGeojson,
    routes.tables,
    none(seq[int64]),
    proc(st: Session, things: seq[int64]): FileText {.raises: [StoreError].} =
      routes.routes(st, things),
  )

proc selectionMark(g: Globals, st: Session): string {.raises: [StoreError].} =
  ## Text that is another when anything else is selected, of any subject whose things are selected themselves, or in
  ## another order.
  var all: string
  for s in g.extensions.get(subjectPoint):
    if s.via.isNone:
      all.add s.name & " " & s.selected(st).join(" ") & "\n"
  sha256Hex(all)[0 ..< 16]

proc makeData(g: Globals, name: string, ticked: Option[seq[int64]], dir: string): Made =
  ## Make what the page asks for by `name`: a value along the distance (`linesCsv`), the paths (a row an activity: its
  ## number, then its `corners`), or the climbs and segments selected and where the activities were on them
  ## (`placesJson`); an activity that has none has no row.  Or the mark of what is selected (`selectionMark`).
  let distance = theLine(g, lnDistance)
  if name == pathName:
    let path = theLine(g, lnPath)
    return makeFile(
      g,
      dir,
      name,
      ufCsv,
      path.tables & distance.tables,
      ticked,
      proc(st: Session, things: seq[int64]): FileText {.raises: [StoreError].} =
        for id in things:
          let row = corners(distance.along(st, id), path.path(st, id))
          if row.len > 0:
            result.text.add($id & "," & row & "\n")
      ,
    )
  if name == placesName:
    let known = theLine(g, lnPlaces)
    return makeFile(
      g,
      dir,
      name,
      ufJson,
      known.tables & distance.tables,
      ticked,
      proc(st: Session, things: seq[int64]): FileText {.raises: [StoreError].} =
        let places = known.places(st, things)
        var along: Table[int64, seq[LinePoint]]
        for p in places:
          for s in p.stretches:
            if s.thing notin along:
              along[s.thing] = distance.along(st, s.thing)
        result.text = placesJson(places, along),
    )
  if name == selectionName:
    return makeFile(
      g,
      dir,
      name,
      ufJson,
      @[],
      ticked,
      proc(st: Session, things: seq[int64]): FileText {.raises: [StoreError].} =
        FileText(text: escapeJson(selectionMark(g, st))),
    )
  for l in linesOf(g, lnValue):
    if l.name == name:
      let line = l
      return makeFile(
        g,
        dir,
        name,
        ufCsv,
        line.tables & distance.tables,
        ticked,
        proc(st: Session, things: seq[int64]): FileText {.raises: [StoreError].} =
          var made: seq[(int64, seq[float])]
          for id in things:
            let sample = sampled(distance.along(st, id), line.make(st, id))
            if sample.anyIt(not it.isNaN):
              made.add (id, sample)
          result.text = linesCsv(made),
      )
  Made(status: failure(g, "nch map", ~"the map has no data called '{name}'"))

proc valuesHad(g: Globals): seq[MapLine] {.raises: [StoreError].} =
  ## The values that any activity of the selection has, from the data as they are (work not yet done, a ride's terrain
  ## not stored, is not started here: the page is not to wait for it).
  let st = openSession(g)
  defer:
    st.close()
  st.reading:
    let things = thingsOf(st, mapped(g), none(seq[int64]))
    for l in linesOf(g, lnValue):
      for id in things:
        if l.make(st, id).anyIt(not it.value.isNaN):
          result.add l
          break

proc makePage(g: Globals, dir: string): Made =
  ## Make the page, which fetches its data.
  try:
    # (the mark first: a selection made meanwhile is then seen as another)
    let st = openSession(g)
    let mark =
      try:
        selectionMark(g, st)
      finally:
        st.close()
    let path = cacheFile(dir, fileStem("page"), ufHtml)
    writeAtomic(path, pageHtml(valuesHad(g), g.selectedPicks(mapped(g)), g.theme, mark))
    result = Made(paths: @[path])
  except IOError, OSError:
    result = Made(status: cannotWrite(g, "nch map", dir))
  except TemplateError as e:
    result = Made(status: templateFailure(g, "nch map", e.msg))
  except StoreError as e:
    result = Made(status: failure(g, "nch map", e.msg))

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch map ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g, g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch map", usageText(g, g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch map", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  runView(
    g,
    p.web,
    View(
      command: commandName,
      address: commandName,
      # (the data are those of the selection when the page is asked for)
      nothing: proc(): Option[int] =
        stopIfEmpty(g, mapped(g), true, "nch map"),
      page: proc(dir: string): Made =
        makePage(g, dir),
      data: proc(name, dir: string): Made =
        makeData(g, name, p.things, dir),
      files: proc(dir: string): Made =
        makeRoutes(g, dir),
      asked: p.data,
    ),
  )

## `nch map [SUBJECT]`: a subject on a map.  The map is a view (it knows no subject): the packages that manage a subject
## contribute the frames of it (`map/frames`: the routes of the selected activities, the climbs they went up ...), each
## made as a GeoJSON file of its own in the cache directory (every feature says what it is, in `kind`, and nothing about
## how it looks), and a page, drawn by Leaflet in the browser, decides the look: each frame has a style of its own,
## which its provider ships.
##
## A map is a live view: it shows the selection of the subject as it is when a frame is made, and each is made again
## whenever it is shown.  The page is the subject's (`/map/activities`, `map-activities.html`) and lists every frame of
## it; the frames ticked are fetched from the same address with `?frame=NAME` (the worker with `--frame`), and the
## browser remembers which are ticked.  It lists the
## things of the selection too, all ticked at first: with some of them, every frame is made of those (`?things=12.15`).
## The files are named by the subject and the frame
## (`map-activities-routes.geojson`); `--file` makes those of `--frames`.
##
## This module is above `subject`: it reads the registry of subjects and of frames, and nothing of the packages that
## provide them.

import std/[math, options, sequtils, sets, strutils, tables]
import ../../../core/[errors, extension, globals]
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
import ./[frames, lines, page, params]

{.push raises: [].}

const commandName* = "map" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch map`, described (for tab completion).
  mapSpec().argsDoc

const
  intro = @[
    ~"Show a subject on a map: by default the activities of the selection (see `nch activities --select`).  What is drawn are the subject's frames, the layers in the table below, each made by the package that knows about it: the page lists them, and you tick the ones to draw (the browser remembers them for the next time; at first, those marked *).  It serves the page on localhost and opens it in a browser (one server serves every page, and keeps running after the command returns: `--stop` stops it); with `--file` it makes a GeoJSON file for each frame (those of `--frames`) in the cache directory instead, and prints where.  A click on anything drawn says what it is."
  ]
  notes = @[
    ~"A frame is made from the data as they are when it is shown: reload the page to see the selection as it is now.  The address of the page is the subject's (/map/activities), so a bookmark keeps the subject, not the activities."
  ]

const defaultSubject* = "activities" ## the subject when none is given

proc usageText*(g: Globals, room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction, the options and the subjects with their frames, wrapped to the room.
  usageOf(
    commandName,
    headOptions,
    mapSpec().argsDoc,
    room,
    intro,
    notes,
    @[
      (
        "subjects and frames",
        frameTable(
          g.extensions.get(subjectPoint),
          g.extensions.get(mapFramePoint),
          room,
          defaultSubject,
        ),
      )
    ],
  )

type Chosen = ViewChoice[MapFrame] ## the subject, and the frames drawn

proc thingsOf(
    st: Session, s: Subject, ticked: Option[seq[int64]]
): seq[int64] {.raises: [StoreError].} =
  ## What a frame is made of: the user's selection of the subject, or those of it that are ticked.
  result = s.selected(st)
  if ticked.isSome:
    let wanted = ticked.get.toHashSet
    result.keepItIf(it in wanted)
    if result.len == 0:
      raiseStore("the selection has changed: load the page again")

func fileStem(
    subject: string, frame: Option[string], ticked = none(seq[int64])
): string =
  ## What a file is named: `map-activities` (the page), `map-activities-routes` (a frame),
  ## `map-activities-routes-5f2a...` (a frame of those ticked, by the hash of which they are: two asked for at once are
  ## two files).
  var parts = @[commandName, subject]
  if frame.isSome:
    parts.add frame.get
  if ticked.isSome:
    parts.add sha256Hex(ticked.get.join(" "))[0 ..< 16]
  parts.join("-")

proc makeFrames(
    g: Globals,
    c: Chosen,
    frames: seq[MapFrame],
    ticked: Option[seq[int64]],
    dir: string,
): Made =
  ## Make the file of each frame (`makeFrameFiles`).
  makeFrameFiles(
    g,
    commandName,
    dir,
    frames,
    proc(st: Session, f: MapFrame): seq[Line] {.raises: [StoreError].} =
      upkept(g, st, commandName, f.tables),
    proc(st: Session, f: MapFrame): Written {.raises: [StoreError].} =
      let made = f.make(st, thingsOf(st, c.subject, ticked))
      Written(
        stem: fileStem(c.subject.name, some(f.name), ticked),
        kind: ufGeojson,
        text: made.geojson,
        warnings: made.warnings,
      ),
  )

proc linesOf(g: Globals, subject: string, kind: LineKind): seq[MapLine] =
  ## What the plots know of the things of the subject: the values, the places, or (one of each, if there are values)
  ## the distance and the path.
  g.extensions.get(mapLinePoint).filterIt(it.subject == subject and it.kind == kind)

proc makeLines(
    g: Globals,
    c: Chosen,
    name: string,
    tables: seq[string],
    ticked: Option[seq[int64]],
    dir: string,
    text:
      proc(st: Session, things: seq[int64]): string {.closure, raises: [StoreError].},
    kind = ufCsv,
): Made =
  ## Make a file for the plots of the page, of the things ticked.
  makeFrameFiles(
    g,
    commandName,
    dir,
    @[name],
    proc(st: Session, name: string): seq[Line] {.raises: [StoreError].} =
      upkept(g, st, commandName, tables),
    proc(st: Session, name: string): Written {.raises: [StoreError].} =
      Written(
        stem: fileStem(c.subject.name, some(name), ticked),
        kind: kind,
        text: text(st, thingsOf(st, c.subject, ticked)),
      ),
  )

proc makeAsked(
    g: Globals, c: Chosen, name: string, ticked: Option[seq[int64]], dir: string
): Option[Made] =
  ## Make what the plots of the page ask for by `name`, if it is theirs: a value along the distance (`linesCsv`), the
  ## paths (a row a thing: its number, then its `corners`), or the places selected and where they were on them
  ## (`placesJson`).  A thing that has none has no row.
  let distances = linesOf(g, c.subject.name, lnDistance)
  if distances.len == 0:
    return
  let distance = distances[0]
  let values = linesOf(g, c.subject.name, lnValue).filterIt(it.name == name)
  if values.len > 0:
    let l = values[0]
    return some makeLines(
      g,
      c,
      name,
      l.tables & distance.tables,
      ticked,
      dir,
      proc(st: Session, things: seq[int64]): string {.raises: [StoreError].} =
        var made: seq[(int64, seq[float])]
        for id in things:
          let sample = sampled(distance.along(st, id), l.make(st, id))
          if sample.anyIt(not it.isNaN):
            made.add (id, sample)
        linesCsv(made),
    )
  if name == pathName:
    let path = linesOf(g, c.subject.name, lnPath)[0]
    return some makeLines(
      g,
      c,
      name,
      path.tables & distance.tables,
      ticked,
      dir,
      proc(st: Session, things: seq[int64]): string {.raises: [StoreError].} =
        for id in things:
          let row = corners(distance.along(st, id), path.path(st, id))
          if row.len > 0:
            result.add($id & "," & row & "\n")
      ,
    )
  if name == placesName:
    let known = linesOf(g, c.subject.name, lnPlaces)
    var tables = distance.tables
    for l in known:
      tables.add l.tables
    return some makeLines(
      g,
      c,
      name,
      tables,
      ticked,
      dir,
      proc(st: Session, things: seq[int64]): string {.raises: [StoreError].} =
        var places: seq[Place]
        for l in known:
          places.add l.places(st, things)
        var along: Table[int64, seq[LinePoint]]
        for p in places:
          for s in p.stretches:
            if s.thing notin along:
              along[s.thing] = distance.along(st, s.thing)
        placesJson(places, along),
      kind = ufJson,
    )

proc valuesHad(g: Globals, c: Chosen): seq[MapLine] {.raises: [StoreError].} =
  ## The values that any thing of the selection has, from the data as they are (work not yet done, a ride's terrain not
  ## stored, is not started here: the page is not to wait for it).
  let values = linesOf(g, c.subject.name, lnValue)
  if values.len == 0:
    return
  let st = openSession(g)
  defer:
    st.close()
  st.reading:
    let things = thingsOf(st, c.subject, none(seq[int64]))
    for l in values:
      for id in things:
        if l.make(st, id).anyIt(not it.value.isNaN):
          result.add l
          break

proc makePage(g: Globals, c: Chosen, dir: string): Made =
  ## Make the page: every frame of the subject, those shown by default ticked (it fetches the data of each frame it
  ## shows).
  try:
    let path = cacheFile(dir, fileStem(c.subject.name, none(string)), ufHtml)
    writeAtomic(
      path,
      pageHtml(
        c.listed, valuesHad(g, c), g.selectedPicks(c.subject), c.subject.name, g.theme
      ),
    )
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
  let chosen = chooseView(g, mapFramePoint, p.asked, "a map", defaultSubject)
  if chosen.kind != pkOk:
    return usageError(g, "nch map", usageText(g, g.room(osErr)), chosen.problem)
  let c = chosen.params
  runView(
    g,
    p.web,
    View(
      command: commandName,
      address: commandName & "/" & c.subject.name,
      # (the address keeps the subject; the data are those of the selection when the page is asked for)
      nothing: proc(): Option[int] =
        stopIfEmpty(g, c.subject, true, "nch map"),
      page: proc(dir: string): Made =
        makePage(g, c, dir),
      frame: proc(name, dir: string): Made =
        # the data of one frame, or of the plots, which the page fetches
        let made = makeAsked(g, c, name, p.things, dir)
        if made.isSome:
          return made.get
        let one = chooseFrames(c.listed, c.subject.name, @[name], "a map")
        if one.kind != pkOk:
          return
            Made(status: usageError(g, "nch map", usageText(g, g.room(osErr)), one.why))
        makeFrames(g, c, one.params, p.things, dir),
      files: proc(dir: string): Made =
        makeFrames(g, c, c.frames, none(seq[int64]), dir),
      frameAsked: p.asked.frame,
    ),
  )

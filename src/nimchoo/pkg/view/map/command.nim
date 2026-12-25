## `nch map [SUBJECT]`: a subject on a map.  The map is a view (it knows no subject): the packages that manage a
## subject contribute the frames of it (`map/frames`: the routes of the selected activities, the climbs they went up ...), each
## made as a GeoJSON file of its own in the cache directory (every feature says what it is, in `kind`, and nothing about how it
## looks), and a page, drawn by Leaflet in the browser, decides the look: each frame has a style of its own, which its provider ships.
##
## A map is a live view: it shows the selection of the subject as it is when a frame is made, and each is made again whenever it is
## shown.  The page is the subject's (`/map/activities`, `map-activities.html`) and lists every frame of it; the frames ticked
## are fetched from the same address with `?frame=NAME` (the worker with `--frame`), and the browser remembers which are ticked.
## With `?thing=N` in the address (`--thing`) the page is of one thing of the subject, whatever is selected.
## The files are named by the subject and the frame (`map-activities-routes.geojson`); `--file` makes those of `--frames`.
##
## This module is above `subject`: it reads the registry of subjects and of frames, and nothing of the packages that provide them.

import std/[options, sequtils, strformat, strutils]
import ../../../core/[errors, extension, globals]
import ../../library/args/[args, usage]
import ../../library/atomic/atomic
import ../../library/ui/style
import ../../resource/cache/cache
import ../../resource/db/store
import ../../resource/web/[launch, pages, view]
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, views]
import ../../registry/upkeep/upkeep
import ./[frames, page, params]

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

proc thingOf(st: Session, s: Subject, id: int64): Pick {.raises: [StoreError].} =
  ## The thing `id` of the subject, which the page's address asks for: one of the user's (not retired).
  let found = s.pick.get.all(st, none(Sorting)).filterIt(it.id == id)
  if found.len == 0:
    raiseStore(fmt"what this map was of is no longer among the {s.name}")
  found[0]

proc thingsOf(
    st: Session, s: Subject, thing: Option[int64]
): seq[int64] {.raises: [StoreError].} =
  ## What the map is of: the one thing, or the user's selection of the subject.
  if thing.isSome:
    @[thingOf(st, s, thing.get).id]
  else:
    s.selected(st)

func fileStem(subject: string, frame: Option[string], thing: Option[int64]): string =
  ## What a file is named: `map-activities` (the page), `map-activities-routes` (a frame), `map-activities-routes-123`
  ## (a frame of one thing).
  var parts = @[commandName, subject]
  if frame.isSome:
    parts.add frame.get
  if thing.isSome:
    parts.add $thing.get
  parts.join("-")

proc makeFrames(
    g: Globals, c: Chosen, thing: Option[int64], frames: seq[MapFrame], dir: string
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
      let made = f.make(st, thingsOf(st, c.subject, thing))
      Written(
        stem: fileStem(c.subject.name, some(f.name), thing),
        kind: ufGeojson,
        text: made.geojson,
        warnings: made.warnings,
      ),
  )

proc titleOf(
    g: Globals, s: Subject, thing: Option[int64]
): string {.raises: [StoreError].} =
  ## What the page is called: "Map of activities", or the one thing, as the subject says it.
  if thing.isNone:
    return "Map of " & s.name
  let st = openSession(g)
  defer:
    st.close()
  thingOf(st, s, thing.get).label & " (map)"

proc makePage(g: Globals, c: Chosen, thing: Option[int64], dir: string): Made =
  ## Make the page: every frame of the subject, those shown by default ticked (it fetches the data of each frame it shows).
  try:
    let path = cacheFile(dir, fileStem(c.subject.name, none(string), thing), ufHtml)
    writeAtomic(path, pageHtml(c.listed, titleOf(g, c.subject, thing)))
    result = Made(paths: @[path])
  except IOError, OSError:
    result = Made(status: cannotWrite(g, "nch map", dir))
  except TemplateError as e:
    result = Made(status: templateFailure(g, "nch map", e.msg))
  except StoreError as e:
    result = Made(status: failure(g, "nch map", e.msg))

proc subjectsShown(ext: Extensions): seq[string] {.nimcall, raises: [].} =
  ## The subjects a map can show one thing of.
  let frames = ext.get(mapFramePoint)
  for s in ext.get(subjectPoint):
    if s.pick.isSome and framesOf(frames, s.name).len > 0:
      result.add s.name

proc openThing(
    g: Globals, subject: string, id: int64
): Option[Line] {.nimcall, raises: [].} =
  ## The map of one thing, in the browser.
  openPage(g, commandName, fmt"{commandName}/{subject}", "thing=" & $id)
    # (an address, not text to read)

const thingKey* = ThingKey(
  key: 'M',
  does: "a map of it, in the browser",
  subjects: subjectsShown,
  open: openThing,
) ## from the window that shows a thing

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
  if p.thing.isSome and c.subject.pick.isNone:
    return usageError(
      g,
      "nch map",
      usageText(g, g.room(osErr)),
      ~"{c.subject.name} cannot be shown one by one",
    )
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
        makePage(g, c, p.thing, dir),
      frame: proc(name, dir: string): Made =
        # the data of one frame, which the page fetches
        let one = chooseFrames(c.listed, c.subject.name, @[name], "a map")
        if one.kind != pkOk:
          return
            Made(status: usageError(g, "nch map", usageText(g, g.room(osErr)), one.why))
        makeFrames(g, c, p.thing, one.params, dir),
      files: proc(dir: string): Made =
        makeFrames(g, c, none(int64), c.frames, dir),
      frameAsked: p.asked.frame,
    ),
  )

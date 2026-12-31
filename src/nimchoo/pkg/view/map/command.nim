## `nch map`: the selected activities on a map.  The map is a view: it says what it needs (`lines.nim`),
## and the packages that know the activities give it.
##
## It is live: the page (`/map`, `map.html`) lists the activities selected when it is loaded, and fetches what it draws
## from the same address with `?data=NAME` (the worker with `--data`; `map-NAME.csv`), made from the data as they are.
## The page finds out by itself that something else has been selected, and loads itself again.

import std/[json, math, options, sequtils, sets, strutils, tables]
import ../../../core/[errors, extension, globals, line, markup]
import ../../library/args/[args, usage]
import ../../library/hashing/hashing
import ../../library/readings/readings
import ../../library/ui/style
import ../../resource/cache/cache
import ../../resource/db/store
import ../../resource/web/view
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
    ~"Show the selected activities on a map (see `nch activities --select`), with plots of their values along the way, compared at any place you click; `?` on the page lists what it does.  The climbs and segments that are selected can pick out the parts of the routes that are on them.  It serves the page on localhost and opens it in a browser (one server serves every page, and keeps running after the command returns: `--stop` stops it)."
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

proc selectionMark(g: Globals, st: Session): string {.raises: [StoreError].} =
  ## Text that is another when anything else is selected, of any subject whose things are selected themselves, or in
  ## another order: which database it is, a hyphen (the page forgets what it keeps by number if that is another), and
  ## a hash of the numbers.
  var all: string
  for s in g.extensions.get(subjectPoint):
    if s.via.isNone:
      all.add s.name & " " & s.selected(st).join(" ") & "\n"
  $madeAt(st.db) & "-" & sha256Hex(all)[0 ..< 16]

proc theRides(g: Globals): MapRides =
  let all = g.extensions.get(mapRidesPoint)
  doAssert all.len == 1, "one package gives the map where the activities went"
  all[0]

proc dataOf(g: Globals, ticked: Option[seq[int64]]): seq[ViewFile] =
  ## All that the page can ask for, of the activities ticked (none: all that are selected): the routes (a row an
  ## activity: its number, then its `corners`), the places and where the activities were on them (`placesJson`), each
  ## value along the distance (`linesCsv`), an activity that has none having no row; and the mark of what is selected
  ## (`selectionMark`).
  let rides = theRides(g)
  let known = g.extensions.get(mapPlacesPoint)
  proc things(st: Session): seq[int64] {.raises: [StoreError].} =
    thingsOf(st, mapped(g), ticked)

  proc valueFile(value: MapValue): ViewFile =
    ViewFile(
      name: value.name,
      kind: ufCsv,
      tables: value.tables & rides.tables,
      text: proc(st: Session): string {.raises: [StoreError].} =
        var lines: seq[(int64, seq[float])]
        for id in things(st):
          let line = sampled(rides.distance(st, id), value.make(st, id))
          if line.anyIt(not it.isNaN):
            lines.add (id, line)
        linesCsv(lines),
    )

  result = @[
    ViewFile(
      name: pathName,
      kind: ufCsv,
      tables: rides.tables,
      text: proc(st: Session): string {.raises: [StoreError].} =
        for id in things(st):
          let row = corners(rides.distance(st, id), rides.path(st, id))
          if row.len > 0:
            result.add($id & "," & row & "\n")
      ,
    ),
    ViewFile(
      name: placesName,
      kind: ufJson,
      tables: known.mapIt(it.tables).concat & rides.tables,
      text: proc(st: Session): string {.raises: [StoreError].} =
        let shown = things(st)
        var places: seq[Place]
        for k in known:
          places.add k.places(st, shown)
        var along: Table[int64, seq[Sample]]
        for p in places:
          for s in p.stretches:
            if s.thing notin along:
              along[s.thing] = rides.distance(st, s.thing)
        placesJson(places, along),
    ),
    ViewFile(
      name: selectionName,
      kind: ufJson,
      text: proc(st: Session): string {.raises: [StoreError].} =
        escapeJson(selectionMark(g, st)),
    ),
  ]
  for v in g.extensions.get(mapValuePoint):
    result.add valueFile(v)

proc pageText(g: Globals, st: Session): string {.raises: [StoreError, TemplateError].} =
  ## The page, with the values that any activity of the selection has, from the data as they are (work not yet done, a
  ## ride's terrain not stored, is not started here: the page is not to wait for it).
  let subject = mapped(g)
  let things = subject.selected(st)
  var had: seq[MapValue]
  for v in g.extensions.get(mapValuePoint):
    for id in things:
      if v.make(st, id).anyIt(not it.v.isNaN):
        had.add v
        break
  pageHtml(had, subject.pick.get.selection(st), g.theme, selectionMark(g, st))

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
      # (the data are those of the selection when the page is asked for)
      nothing: proc(): Option[int] =
        stopIfEmpty(g, mapped(g), "nch map"),
      prepare: proc(
          st: Session, tables: seq[string]
      ): seq[Line] {.raises: [StoreError].} =
        upkept(g, st, commandName, tables),
      page: ViewFile(
        name: "page",
        kind: ufHtml,
        text: proc(st: Session): string {.raises: [StoreError, TemplateError].} =
          pageText(g, st),
      ),
      data: dataOf(g, p.things),
      asked: p.data,
      part: p.things.map(
        proc(ids: seq[int64]): string =
          sha256Hex(ids.join("."))[0 ..< 16]
      ),
    ),
  )

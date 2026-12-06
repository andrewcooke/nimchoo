## `nch landmarks`: places of your own, named, that come before every other name (a ride that turns round inside a
## landmark's circle is "<landmark> and back", a climb that tops out in it is called by it).  Suggestions: find
## features of GeoNames by part of their name or by nearness to a position, and pick one to make a landmark of.

import std/[options, strformat, strutils]
import ../../library/geo/position
import ../../../core/ruled
import ../../../core/[ask, globals]
import ../../library/ui/[units, vocabulary]
import ../../resource/db/store
import ../../../core/errors
import ./lookup
import ./open
import ../../../core/logfile
import ../../library/args/[args, usage]
import ./params
import ./places
import ./landmarks
import ./suggest
import ../../library/near/near
import ./rides
import ../../spine/user/session

{.push raises: [].}

const commandName* = "landmarks" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads (the user only for `return` and `--rename`)

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch landmarks`, described (for tab completion).
  landmarkSpec().argsDoc

const
  intro = @[
    ~"Your own names for places.  Where something is named (a climb, a ride that turns round), a landmark whose circle holds the place comes before every name GeoNames has.  Without options, list the landmarks."
  ]
  notes = @[
    ~"Landmarks are shared by all users (as the climbs are); `--user` says only whose selected ride `return` is, and whose rides `--rename` names again."
  ]

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction, the options and the notes, wrapped to the room.
  usageOf(commandName, headOptions, landmarkSpec().argsDoc, room, intro, notes)

func suggestionLines(rows: seq[Suggestion], withDistance: bool, room: Room): seq[Line] =
  ## The places found, numbered, as a table (`core/ruled.nim`); how far each is, when near a point.
  var header = @["", "name", "kind", "position"]
  if withDistance:
    header.add "from/km"
  var cells: seq[seq[string]]
  for i, s in rows:
    cells.add @[
      $(i + 1), s.name, fmt"{s.cls} {s.code}", positionText((lon: s.lon, lat: s.lat))
    ]
    if withDistance:
      cells[^1].add kmNumber(s.distanceM)
  ruled(header, cells, room, right = {0, 4})

func landmarkLines(rows: seq[Landmark], room: Room): seq[Line] =
  ## The landmarks as a table (`core/ruled.nim`).
  var cells: seq[seq[string]]
  for l in rows:
    cells.add @[l.name, positionText((lon: l.lon, lat: l.lat)), kmNumber(l.radiusM)]
  ruled(@["landmark", "position", "radius/km"], cells, room, right = {2})

type Resolved = object ## a position as given, found
  case found: bool
  of true:
    pos: Position
    said: Option[Line]
      ## which place or ride it is, when it was not given as a position (a line of its own, in `hide`: bookkeeping)
  of false:
    why: Line ## (`return`: there is no point of return)

proc resolved(
    g: Globals, st: Store, user: Option[Session], point: Point
): Resolved {.raises: [StoreError].} =
  ## A position as given: itself, the place the name means (there is no search to try: the likeliest,
  ## `places.placeNamed`), or the selected ride's point of return, with a note of which.
  case point.kind
  of ptGiven:
    case point.locus.kind
    of loPoint:
      Resolved(found: true, pos: point.locus.at, said: none(Line))
    of loName:
      let p = placeNamed(st, point.locus.name)
      Resolved(
        found: true, pos: (lon: p.lon, lat: p.lat), said: some(~"<hide {p.said}>")
      )
  of ptReturn:
    let r = selectedReturn(g, user.get) # (`usesUser`)
    case r.kind
    of rkFound:
      Resolved(
        found: true, pos: r.at, said: some(~"<hide the point of return of {r.ride}>")
      )
    of rkNone:
      Resolved(found: false, why: r.why)

func usesUser(p: Params): bool =
  ## Whether the command needs the user: `return` (whose selection), `--rename` (whose rides).
  func isReturn(s: Suggest): bool =
    s.kind == skNear and s.near.kind == ptReturn

  case p.action
  of laList, laSearch:
    false
  of laDelete:
    p.deleted.rename
  of laNear:
    p.suggest.isReturn
  of laAddAt:
    p.placed.rename or p.placed.at.kind == ptReturn
  of laAddPicked:
    p.picked.rename or p.picked.suggestions.isReturn

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch landmarks ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch landmarks", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch landmarks", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  var st: Store
  var user: Option[Session]
    # (the user only when it is needed: the landmarks are everybody's, and a database with no user has them too)
  try:
    if p.usesUser:
      user = some(openSession(g))
      st = user.get.store
    else:
      st = openStore(g)
  except StoreError as e:
    return failure(g, "nch landmarks", e.msg)

  proc renamed(at: Position, radiusM: float, rename: bool): int =
    ## `--rename`: the user's rides near the new landmark named again.
    if rename:
      renameRidesNear(g, user.get, at, radiusM, "nch landmarks") # (`usesUser`)
    else:
      exitOk

  try:
    case p.action
    of laDelete:
      let d = p.deleted
      let found = findLandmark(st, d.name)
      if found.isNone:
        return failure(g, "nch landmarks", ~"there is no landmark called '{d.name}'")
      let refused = askDelete(g, fmt"the landmark {found.get.name}", parsed.yOrN)
      if refused.isSome:
        return refused.get
      let l = found.get
      deleteLandmark(st, l.id)
      let said = fmt"deleted the landmark {l.name}"
      g.log.log(lvInfo, commandName, leDeleted, said)
      sayDeleted(g, plain(said))
      return renamed((lon: l.lon, lat: l.lat), l.radiusM, d.rename)
    of laAddAt:
      let a = p.placed
      let at = resolved(g, st, user, a.at)
      if not at.found:
        return failure(g, "nch landmarks", at.why)
      addLandmark(st, a.name, at.pos.lon, at.pos.lat, a.radiusM)
      if at.said.isSome:
        g.show(osErr, at.said.get)
      let said = ~"made the landmark <good {a.name.strip}> at {positionText(at.pos)} ({radiusText(a.radiusM / 1000.0)})"
      g.log.log(lvInfo, commandName, leSaved, said.text)
      g.done(said)
      return renamed(at.pos, a.radiusM, a.rename)
    of laSearch, laNear, laAddPicked:
      let suggest = if p.action == laAddPicked: p.picked.suggestions else: p.suggest
      var found: seq[Suggestion]
      case suggest.kind
      of skSearch:
        found = searchByName(st, suggest.text)
      of skNear:
        # the names round the position are read (and fetched) first
        let near = resolved(g, st, user, suggest.near)
        if not near.found:
          return failure(g, "nch landmarks", near.why)
        if near.said.isSome:
          g.show(osErr, near.said.get)
        let names = openNames(
          g,
          st,
          commandName,
          proc(line: Line) {.closure, raises: [].} =
            g.show(osErr, line),
        )
        if names.isSome:
          try:
            discard names.get.prepare([near.pos.lon], [near.pos.lat], 2000.0)
          except OfflineError:
            g.show(
              osErr,
              ~"`--offline`: only the names already loaded for that area are suggested",
            )
        found = featuresAround(st, near.pos.lon, near.pos.lat)
      if p.action == laAddPicked:
        let a = p.picked
        if a.pick > found.len:
          return failure(
            g, "nch landmarks", ~"there is no suggestion {a.pick} ({found.len} found)"
          )
        let s = found[a.pick - 1]
        addLandmark(st, a.name, s.lon, s.lat, a.radiusM)
        let said = ~"made the landmark <good {a.name.strip}> at {s.name}, {positionText((lon: s.lon, lat: s.lat))} ({radiusText(a.radiusM / 1000.0)})"
        g.log.log(lvInfo, commandName, leSaved, said.text)
        g.done(said)
        return renamed((lon: s.lon, lat: s.lat), a.radiusM, a.rename)
      if found.len == 0:
        g.show(
          osOut,
          (
            if suggest.kind == skSearch:
              ~"nothing is called like that among the names loaded (the places you have ridden)"
            else:
              ~"no features within 2 km"
          ),
        )
        return exitOk
      g.showAll(osOut, suggestionLines(found, suggest.kind == skNear, g.room(osOut)))
      g.done(listDone(found.len, none(int), "feature", "features"))
      return exitOk
    of laList:
      let rows = listLandmarks(st)
      if rows.len == 0:
        g.show(
          osOut,
          ~"no landmarks: `nch landmarks --search TEXT` suggests places to make one of",
        )
      else:
        g.showAll(osOut, landmarkLines(rows, g.room(osOut)))
        g.done(listDone(rows.len, none(int), "landmark", "landmarks"))
      return exitOk
  except StoreError, DownloadError:
    failure(g, "nch landmarks", getCurrentExceptionMsg())

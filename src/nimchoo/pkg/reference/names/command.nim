## `nch landmarks`: places of your own, named, that come before every other name (a ride that turns round inside a
## landmark's circle is "<landmark> and back", a climb that tops out in it is called by it).  Suggestions: find
## features of GeoNames by part of their name or by nearness to a position, and pick one to make a landmark of.

import std/[options, sequtils, strformat, strutils]
import ../../../core/[ask, errors, extension, globals, logfile, tabular]
import ../../library/args/[args, usage]
import ../../library/editable/editable
import ../../library/geo/position
import ../../library/near/near
import ../../library/ui/[pager, units, vocabulary]
import ../../resource/db/[given, store]
import ../../spine/user/session
import ../../registry/upkeep/[step, upkeep]
import ./[changes, landmarks, lookup, open, params, places, rides, suggest]

{.push raises: [].}

const commandName* = "landmarks" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads (the user only for `return`)

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch landmarks`, described (for tab completion).
  landmarkSpec().argsDoc

const
  intro = @[
    ~"Your own names for places.  Where something is named (a climb, a ride that turns round), a landmark whose circle holds the place comes before every name GeoNames has.  Without options, list the landmarks."
  ]
  notes = @[
    ~"Landmarks are shared by all users (as the climbs are); `--user` says only whose selected ride `return` is.  A landmark made, changed or deleted names again the rides that pass through its circle (as it was and as it is), every user's."
  ]

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction, the options and the notes, wrapped to the room.
  usageOf(commandName, headOptions, landmarkSpec().argsDoc, room, intro, notes)

func suggestionLines(rows: seq[Suggestion], withDistance: bool, room: Room): Ruled =
  ## The places found, numbered, as a table (`core/tabular.nim`); how far each is, when near a point.
  var header = @["", "name", "kind", "position"]
  if withDistance:
    header.add "from"
  var table = grid(header)
  for i, s in rows:
    var cells = @[
      $(i + 1), s.name, fmt"{s.cls} {s.code}", positionText((lon: s.lon, lat: s.lat))
    ].mapIt(plain(it))
    if withDistance:
      cells.add lineOf(km(s.distanceM))
    table.rows.add row(cells)
  ruledRows(table, room)

type Resolved = object ## a position as given, found
  case found: bool
  of true:
    pos: Position
    said: Option[string]
      ## which place or ride it is, when it was not given as a position: said with what was done there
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
      Resolved(found: true, pos: point.locus.at, said: none(string))
    of loName:
      let p = placeNamed(st, point.locus.name)
      Resolved(found: true, pos: (lon: p.lon, lat: p.lat), said: some(p.said))
  of ptReturn:
    let r = selectedReturn(g, user.get) # (`usesUser`)
    case r.kind
    of rkFound:
      Resolved(found: true, pos: r.at, said: some("the point of return of " & r.ride))
    of rkNone:
      Resolved(found: false, why: r.why)

func whereText(r: Resolved): string =
  ## Where a position given is, for what was done there: "the point of return of 2026-12-05 09:22-13:26 (cycling),
  ## -33.3472,-70.3558", or the position alone if it was given as one.
  if r.said.isSome:
    r.said.get & ", " & positionText(r.pos)
  else:
    positionText(r.pos)

func usesUser(p: Params): bool =
  ## Whether the command needs a user: `return` (whose selection), and a landmark made, changed or deleted (the rides
  ## named again are every user's, but what is brought up to date is asked for by a user).
  case p.action
  of laSuggest:
    p.suggest.kind == skNear and p.suggest.near.kind == ptReturn
  of laAddPicked:
    true
  of laChange:
    p.change.kind != akList

func landmarkOf(m: Mark): Landmark =
  Landmark(id: m.id, name: m.name.strip, lon: m.lon, lat: m.lat, radiusM: m.radiusM)

proc keepLandmark(g: Globals, st: Store, l: Landmark) =
  ## The landmark's line in the script of settings (`db/given`).
  g.keep(
    st.path,
    @["landmarks", "--add", l.name],
    @["--at", $l.lat & "," & $l.lon, "--size", radiusText(l.radiusM / 1000.0)],
  )

proc isThere(g: Globals, st: Store, new: Landmark): bool {.raises: [StoreError].} =
  ## Whether the landmark is there already, the same (and says so): a script may make it again.
  const (sameDegrees, sameM) = (1e-6, 1.0)
  let old = findLandmark(st, new.name)
  if old.isNone:
    return false
  let l = old.get
  result =
    abs(l.lon - new.lon) < sameDegrees and abs(l.lat - new.lat) < sameDegrees and
    abs(l.radiusM - new.radiusM) < sameM
  if result:
    g.done(~"nothing to do: there is a landmark {l.name} there already")
    g.keepLandmark(st, l)

proc list(g: Globals, st: Store, a: Action[Mark]): int {.raises: [StoreError].} =
  let shown = landmarksNamed(st, a.names).mapIt(markOf(it))
  if shown.len == 0 and a.names.len == 0:
    g.show(
      osOut,
      ~"no landmarks: `nch landmarks --search TEXT` suggests places to make one of",
    )
    return exitOk
  let k = landmarkKind()
  let total =
    if a.names.len > 0:
      some(listLandmarks(st).len)
    else:
      none(int)
  g.showTabled(
    Tabled(
      table: table(k, shown, shown.mapIt(false), g.room(osOut).boundless),
      last: some(doneLine(listDone(shown.len, total, "landmark", "landmarks"))),
    )
  )
  exitOk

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

  let changes = g.extensions.get(landmarkChangePoint)
  proc named(): int =
    ## What the landmark took the names of, named again (`usesUser`).
    let kept = bringUpToDate(g, user.get, commandName, shAll, changes.tasksOf)
    g.sayAdvisories(commandName, kept.advisories)
    if kept.ok: exitOk else: exitFailure

  try:
    case p.action
    of laChange:
      let a = p.change
      case a.kind
      of akList:
        return list(g, st, a)
      of akAdd:
        let at = resolved(g, st, user, a.draft.at.get) # (else `laAddPicked`)
        if not at.found:
          return failure(g, "nch landmarks", at.why)
        let m = made(landmarkKind(), a, Mark(radiusM: defaultRadiusM))
        let new = Landmark(
          name: m.name.strip, lon: at.pos.lon, lat: at.pos.lat, radiusM: m.radiusM
        )
        if g.isThere(st, new):
          return exitOk
        addLandmark(st, changes, new.name, new.lon, new.lat, new.radiusM)
        g.keepLandmark(st, new)
        let said = ~"made the landmark <good {m.name.strip}> at {whereText(at)} ({radiusText(m.radiusM / 1000.0)})"
        g.log.log(lvInfo, commandName, leSaved, said.text)
        g.done(said)
        return named()
      of akEdit:
        let old = findLandmark(st, a.target)
        if old.isNone:
          return failure(
            g,
            "nch landmarks",
            ~"there is no landmark called '{a.target}' (see `nch landmarks`)",
          )
        var m = edited(landmarkKind(), a, markOf(old.get))
        var where = positionText((lon: m.lon, lat: m.lat))
        if m.at.isSome:
          let at = resolved(g, st, user, m.at.get)
          if not at.found:
            return failure(g, "nch landmarks", at.why)
          (m.lon, m.lat) = (at.pos.lon, at.pos.lat)
          where = whereText(at)
        updateLandmark(st, changes, old.get, landmarkOf(m))
        g.forget(st.path, @["landmarks", "--add", old.get.name])
        g.keepLandmark(st, landmarkOf(m))
        let said = ~"changed the landmark <good {m.name.strip}>: at {where} ({radiusText(m.radiusM / 1000.0)})"
        g.log.log(lvInfo, commandName, leSaved, said.text)
        g.done(said)
        return named()
      of akDelete:
        let doomed = landmarksNamed(st, a.names)
        if doomed.len == 0:
          g.warn(~"no landmark to delete")
          return exitOk
        let names = sayList(doomed.mapIt(it.name))
        let what =
          if doomed.len == 1:
            fmt"the landmark {names}"
          else:
            fmt"{doomed.len} landmarks, {names}"
        let refused = askDelete(g, what, parsed.yOrN)
        if refused.isSome:
          return refused.get
        for l in doomed:
          deleteLandmark(st, changes, l)
          g.forget(st.path, @["landmarks", "--add", l.name])
        let said = fmt"deleted {what}"
        g.log.log(lvInfo, commandName, leDeleted, said)
        sayDeleted(g, plain(said))
        return named()
    of laSuggest, laAddPicked:
      let suggest = if p.action == laAddPicked: p.suggestions else: p.suggest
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
          g.show(osErr, plain(near.said.get))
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
              ~"`--no-network`: only the names already loaded for that area are suggested",
            )
        found = featuresAround(st, near.pos.lon, near.pos.lat)
      if p.action == laAddPicked:
        if p.pick > found.len:
          return failure(
            g, "nch landmarks", ~"there is no suggestion {p.pick} ({found.len} found)"
          )
        let s = found[p.pick - 1]
        let new =
          Landmark(name: p.name.strip, lon: s.lon, lat: s.lat, radiusM: p.radiusM)
        if g.isThere(st, new):
          return exitOk
        addLandmark(st, changes, new.name, new.lon, new.lat, new.radiusM)
        g.keepLandmark(st, new)
        let said = ~"made the landmark <good {p.name.strip}> at {s.name}, {positionText((lon: s.lon, lat: s.lat))} ({radiusText(p.radiusM / 1000.0)})"
        g.log.log(lvInfo, commandName, leSaved, said.text)
        g.done(said)
        return named()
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
      let near = suggest.kind == skNear
      g.showTabled(
        Tabled(
          table: suggestionLines(found, near, g.room(osOut).boundless),
          last: some(doneLine(listDone(found.len, none(int), "feature", "features"))),
        )
      )
      return exitOk
  except StoreError, DownloadError:
    failure(g, "nch landmarks", getCurrentExceptionMsg())

## `nch users`: the users, and what is known about each for training calculations (their
## functional threshold heart rate and heart-rate zones).  A user's name is the key for `--user`; `nch users`
## makes users (never implicitly, so a typo cannot), renames them and sets their FTHR and zones.
##
## What else a user has (the activities, say) is said by the packages above this one, through the extension point
## `user/has`: each is a column of the list and a part of what a delete says it will remove.

import std/[options, strformat]
import ../../../core/[ask, errors, extension, globals, logfile, tabular]
import ../../library/args/[args, usage]
import ../../library/ui/[pager, quantity, units, vocabulary]
import ../../resource/db/[statement, store]
import ./[has, keep, made, params, profile, session, users, zones]

{.push raises: [].}

const commandName* = "users" ## what the user types after `nch`
const headOptions* = hoDb ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch users`, described (for tab completion).
  userSpec().argsDoc

const
  intro = @[
    ~"Without options, show the users.  One user is always the default: the first, until another is made so.  (The users are named after the command, not by `--user` before it.)"
  ]
  notes = @[~"Names have 1 to 32 letters, digits and _ . - (not starting with -)."]

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction, the options and the notes, wrapped to the room.
  usageOf(commandName, headOptions, userSpec().argsDoc, room, intro, notes)

func recalculated(): Line =
  ## Said when the FTHR or the zones change: the packages that work things out from them (`models`) do it again, by
  ## themselves.
  ~" (what is worked out from it is worked out again)"

proc userLines*(
    st: Store, has: seq[UserHas], room: Room
): Ruled {.raises: [StoreError].} =
  ## The users as a table (`core/tabular.nim`), one to a row: name, FTHR ("-" if not set), zones, what the other
  ## packages say they have (`has`: how many activities, say), and "yes" for the default user.
  var header = @["user", "fthr", "zones"]
  for h in has:
    header.add h.heading
  var rows: seq[Row]
  for r in st.db.query(
    tuple[id: int64, name: string, fthr: Option[int], isDefault: bool],
    """select u.id, u.name, p.fthr_bpm, u.is_default
      from user u left join user_profile p on p.user_id = u.id order by u.name""",
  ):
    var cells = @[
      plain(r.name),
      lineOf(
        r.fthr
          .map(
            proc(b: int): Amount =
              written(quHeartRate, float(b))
          )
          .get(noAmount)
      ),
      lineOf(Amount(showZones(zonesOf(st.db, UserId(r.id))) & "%")),
        # (the unit once, after the list)
    ]
    for h in has:
      cells.add plain(count(h.count(st.db, UserId(r.id))))
    cells.add plain(if r.isDefault: "yes" else: "")
    rows.add row(cells)
  header.add "default"
  ruledRows(grid(header, rows), room)

proc userCount(st: Store): int {.raises: [StoreError].} =
  st.db.scalar(int, "select count(*) from user")

proc isAs(
    g: Globals, st: Store, id: UserId, n: NewUser
): bool {.raises: [StoreError].} =
  ## Whether the user there is, `id`, is as the one to be made (and says so): what `--add` gives is so already.
  result =
    (n.fthr.isNone or fthrOf(st.db, id) == n.fthr) and
    (n.zones.isNone or zonesOf(st.db, id) == n.zones.get) and not n.makeDefault
  if result:
    g.done(~"nothing to do: there is a user {n.name} already")

proc isDone(e: EditUser, st: Store): bool {.raises: [StoreError].} =
  ## Whether all that is asked is a new name, and it was given before: no user has the old one, and one has the new.
  e.rename.isSome and e.fthr.kind == ckKeep and e.zones.kind == ckKeep and
    not e.makeDefault and st.db.lookupUser(e.name).isNone and
    st.db.lookupUser(e.rename.get).isSome

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch users ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch users", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch users", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, "nch users", e.msg)
  try:
    case p.action
    of uaList:
      g.showTabled(
        Tabled(
          table: userLines(st, g.extensions.get(userHasPoint), g.room(osOut).boundless),
          last: some(doneLine(listDone(userCount(st), none(int), "user", "users"))),
        )
      )
      return exitOk
    of uaDelete:
      let id = findUser(st, p.delete.name)
      var has: seq[string]
      for h in g.extensions.get(userHasPoint):
        has.add counted(h.count(st.db, id), h.one, h.heading)
      let what = deleteText(has, p.delete.name)
      let refused = askDelete(g, fmt"{what} from {st.path}", parsed.yOrN)
      if refused.isSome:
        return refused.get
      deleteUser(st, id)
      g.forgetUser(st.path, p.delete.name)
      g.log.log(lvInfo, commandName, leDeleted, fmt"{what} from {st.path}")
      sayDeleted(g, fmt"deleted {what}")
      return exitOk
    of uaAdd:
      let n = p.add
      let there = st.db.lookupUser(n.name)
      if there.isSome:
        if g.isAs(st, there.get, n):
          return exitOk
        return failure(g, "nch users", ~"there is a user called '{n.name}' already")
      var said = ~"made the user {n.name}"
      st.writing:
        let id = makeUser(st, g.extensions.get(userMadePoint), n.name)
        if n.makeDefault:
          setDefaultUser(st, id)
          said.add ~", the default"
        if n.fthr.isSome:
          said.add ~", with an FTHR of {n.fthr.get}"
          setFthr(st, id, n.fthr.get)
        if n.zones.isSome:
          said.add ~", with zones {showZones(n.zones.get)}"
          setZones(st, id, n.zones.get)
      g.keepMade(st.path, n.name)
      if n.fthr.isSome:
        g.keepFthr(st.path, n.name, n.fthr)
      if n.zones.isSome:
        g.keepZones(st.path, n.name, n.zones)
      if n.makeDefault:
        g.keepDefault(st.path, n.name)
      g.log.log(lvInfo, commandName, leSaved, said.text)
      g.done(said)
      return exitOk
    of uaEdit:
      let e = p.edit
      if e.isDone(st):
        g.done(~"nothing to do: {e.name} is called {e.rename.get} already")
        return exitOk
      let id = findUser(st, e.name)
      # everything that can refuse is asked first, and the changes are made together: all or none
      if e.rename.isSome and st.db.lookupUser(e.rename.get).isSome:
        return
          failure(g, "nch users", ~"there is a user called '{e.rename.get}' already")
      var said: seq[Line]
      st.writing:
        case e.fthr.kind
        of ckSet:
          let old = fthrOf(st.db, id)
          setFthr(st, id, e.fthr.value)
          let fthr = quHeartRate.written(float(e.fthr.value))
          said.add ~"set the FTHR of {e.name} to {fthr}" &
            (if old.isSome and old.get != e.fthr.value: recalculated()
            else: @[])
        of ckClear:
          let old = fthrOf(st.db, id)
          clearFthr(st, id)
          said.add ~"forgot the FTHR of {e.name}" &
            (if old.isSome: recalculated() else: @[])
        of ckKeep:
          discard
        case e.zones.kind
        of ckSet:
          let old = zonesOf(st.db, id)
          setZones(st, id, e.zones.value)
          said.add ~"set the zones of {e.name} to {showZones(e.zones.value)}" &
            (if old != e.zones.value: recalculated() else: @[])
        of ckClear:
          let old = zonesOf(st.db, id)
          clearZones(st, id)
          said.add ~"set the zones of {e.name} to the default, {showZones(defaultZones)}" &
            (if old != defaultZones: recalculated() else: @[])
        of ckKeep:
          discard
        if e.makeDefault:
          setDefaultUser(st, id)
          said.add ~"made {e.name} the default user"
        if e.rename.isSome:
          renameUser(st, id, e.rename.get)
          said.add ~"renamed {e.name} to {e.rename.get}"
      case e.fthr.kind
      of ckSet:
        g.keepFthr(st.path, e.name, some(e.fthr.value))
      of ckClear:
        g.keepFthr(st.path, e.name, none(int))
      of ckKeep:
        discard
      case e.zones.kind
      of ckSet:
        g.keepZones(st.path, e.name, some(e.zones.value))
      of ckClear:
        g.keepZones(st.path, e.name, none(Zones))
      of ckKeep:
        discard
      if e.makeDefault:
        g.keepDefault(st.path, e.name)
      if e.rename.isSome:
        g.keepRenamed(st.path, e.name, e.rename.get)
      for line in said:
        g.log.log(lvInfo, commandName, leSaved, line.text)
        g.done(line)
      return exitOk
  except StoreError as e:
    failure(g, "nch users", e.msg)

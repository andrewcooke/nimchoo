## `nch climbs`: the climbs, a kind of sector, whose command is every kind's (`sectors/kindcommand`) with what the
## climbs have of their own: the criteria `--categories` and `--duplicates` (`params.nim`, and the near copies of
## `copies.nim`, listed together), the `ACTION` `--distinct`, and `--all --delete`.  The climbs of the activities that
## have not been looked at are worked out by an import and, for any still lacking, by this command (the tasks `climbs`
## and `climb-names` of `upkeep/tasks`, which it asks for before it reads), and kept (see work.nim).  The climbs are
## shared by all users.

import std/[json, options, sequtils, sets, strformat]
import ../../../core/[ask, errors, globals, line, logfile, manifest]
import ../../library/args/args
import ../../library/ui/[units, vocabulary]
import ../../resource/db/[given, sqltext, statement, store]
import ../../spine/user/session
import ../../registry/subject/values
import ../altitude/rules
import ../sectors/[keep, kindcommand]
import ../sectors/params as sectorParams
import ./[climbvalues, completion, copies, naming, params, sectorkind, work]

{.push raises: [].}

const commandName* = "climbs" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads

proc conditions(
    st: Session, criteria: ClimbCriteria
): seq[Sql] {.nimcall, raises: [StoreError].} =
  ## The climbs' own criteria as conditions: the near copies (among the retired climbs, or the others), and the
  ## categories.
  let own = criteria.own
  if own.duplicates:
    result.add sqlOf("s.id in (select value from json_each(:duplicates))").with(
      "duplicates", jsonList(duplicateClimbs(st, criteria.sector.retired))
    )
  if own.categories.len > 0:
    # (a category is known by the gain it starts at: a climb's is the greatest that its own gain reaches)
    result.add sqlOf(
      """(select max(value) from json_each(:every_least) where value <= c.gain_m)
          in (select value from json_each(:least))"""
    )
      .with("every_least", $(%leastGains))
      .with("least", $(%own.categories.mapIt(leastGains[it])))

proc grouped(
    st: Session, own: ClimbOwn, ids: seq[int64]
): Option[seq[seq[int64]]] {.nimcall, raises: [StoreError].} =
  ## With `--duplicates`, the near copies together, each group shaded as one: the choice is among them.
  if own.duplicates:
    some(groupedByCopies(st, ids))
  else:
    none(seq[seq[int64]])

proc nameOne(
    g: Globals, st: Session, id: int64
): bool {.nimcall, raises: [StoreError].} =
  ## Names the climb from the places near it (what it cannot do, the naming says).
  let named = nameClimbs(
    g,
    st,
    commandName,
    proc(line: Line) {.closure, raises: [].} =
      g.show(osErr, line),
    only = some(id),
  )
  named.named == 1

proc markDistinct(
    g: Globals, st: Session, ids: seq[int64]
): int {.nimcall, raises: [StoreError].} =
  ## `--distinct`: the near copies among the climbs `ids` are not duplicates.
  let among = ids.toHashSet
  var pairs: seq[int64] # (lo, hi, lo, hi ...)
  for (a, b) in copyPairs(st):
    if a in among and b in among:
      pairs.add a
      pairs.add b
      g.keep(
        st.path,
        @[commandName, "--distinct", "--ends"] & endsWords(st, a) & endsWords(st, b),
      )
  st.writing:
    var k = 0
    while k < pairs.len:
      st.db.execute(
        "insert into climb_distinct(lo_id, hi_id) values (:lo, :hi)",
        lo = pairs[k],
        hi = pairs[k + 1],
      )
      k += 2
  let n = pairs.len div 2
  let said =
    if n == 0:
      ~"nothing to do: no two of {counted(ids.len, \"climb\", \"climbs\")} are near copies"
    else:
      ~"{counted(n, \"pair\", \"pairs\")} of near copies marked as not duplicates (`--duplicates` leaves them out)"
  if n > 0:
    g.log.log(lvInfo, "climbs", leSaved, said.plainText)
  g.done(said)
  exitOk

proc deleteClimbs(
    g: Globals, st: Session, yOrN: YesOrNo
): int {.nimcall, raises: [StoreError].} =
  ## `--all --delete`: every climb and the efforts on them go; the next `nch climbs` works them out again.
  let what = describe(countClimbs(st))
  let refused = askDelete(g, what, yOrN)
  if refused.isSome:
    return refused.get
  clearClimbs(st)
  st.reclaim()
  g.log.log(lvInfo, "climbs", leDeleted, fmt"deleted {what} from {st.path}")
  sayDeleted(g, fmt"deleted {what}")
  exitOk

let climbCommand* = SectorCommand[ClimbOwn](
  kind: climbKind,
  valuesOf: climbValues,
  defaultOrder: defaultClimbOrder,
  riddenHelp:
    ~"the climbs that the selected activities went up (see `nch activities --select`)",
  about: ~"the climbs are found in each ride's altitude (the device's and a terrain model's blended: see `nch packages altitude`), once: an import works out those of every activity that has not been looked at (about a minute for two thousand rides), and keeps them; this command works out any that are still lacking.  a ride that goes over part of a climb but not all of it makes a climb of its own.",
  completeNames: completesFrom(completeClimbNames),
  ownOptions: climbOptions(),
  ownGiven: ownGiven,
  conditions: conditions,
  used: used,
  grouped: grouped,
  actions: @[
    OwnAction(
      name: "--distinct",
      help: ~"mark the near copies among the climbs as not duplicates (two roads close together): `--duplicates` no longer finds them",
      run: markDistinct,
    )
  ],
  deleteAll: some(
    DeleteAll(
      help: ~"(with `--all`) delete every climb found, with the efforts on them (of every user), and start again: the next `nch climbs` works them out again from the rides.  Names given by hand go too (the message says how many), until the next import gives them again (see `nch db`).  It asks first (`-y` answers yes).  The climbs are never deleted one at a time: `--retire` hides them",
      run: deleteClimbs,
    )
  ),
  nameOne: nameOne,
) ## the climbs' command, of the pattern of every kind's

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch climbs`, described (for tab completion).
  climbCommand.argsOf(g)

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch climbs ARGS`; returns the exit status.
  climbCommand.runOf(g, args, run)

## `nch segments`: the segments, a kind of sector, whose command is every kind's (`sectors/kindcommand`); they have no
## criteria, actions or deleting of their own.  The segments are worked out by an import and, for any still lacking, by
## this command (the tasks `segments` and `segment-names` of `upkeep/tasks`, which it asks for before it reads).  They
## are shared by all users.

import std/options
import ../../../core/[errors, globals, manifest, markup]
import ../../library/args/args
import ../../spine/user/session
import ../sectors/[kindcommand, params]
import ./[completion, kept, sectorkind, segmentvalues]

{.push raises: [].}

const commandName* = "segments" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads

proc nameOne(
    g: Globals, st: Session, id: int64
): bool {.nimcall, raises: [StoreError].} =
  nameOneSegment(g, st, commandName, id)

let segmentCommand* = withoutOwn(
  SectorCommand[NoOwn](
    kind: segmentKind,
    valuesOf: segmentValues,
    defaultOrder: defaultSegmentOrder,
    riddenHelp: ~"the segments that the selected activities rode along (see `nch activities --select`)",
    about: ~"the segments are the stretches of road that many rides went along whole, found in the cells of 400m the rides went through: an import works them out again from all the rides, and this command works out any that are still lacking.  each is named by the road along most of it and the roads met at its ends.",
    tasks: @["segment-names"],
    completeNames: completesFrom(completeSegmentNames),
    deleteAll: none(DeleteAll),
    nameOne: nameOne,
  )
) ## the segments' command, of the pattern of every kind's

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch segments`, described (for tab completion).
  segmentCommand.argsOf(g)

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch segments ARGS`; returns the exit status.
  segmentCommand.runOf(g, args, run)

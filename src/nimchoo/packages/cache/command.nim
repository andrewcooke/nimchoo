## `nch cache`: the files outside the database (downloads, files unpacked from the program, and the files commands
## make).  With no arguments it says what there is, by kind, and how big; `--delete KIND...` deletes.  All of it
## is fetched, unpacked or made again when needed, so deleting needs no -f.

import std/[options, sequtils, strutils]
import ./cache
import ../../core/[ask, globals, ruled]
import ../util/args/[args, usage]
import ../ui/[style, units]
import ../../core/logfile
import ./[files, params]

{.push raises: [].}

const commandName* = "cache" ## what the user types after `nch`
const headOptions* = hoNone ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch cache`, described (for tab completion).
  cacheSpec().argsDoc

const intro = @[
  ~"Without options, say what is in the cache directory, by kind, and how big.  The cache holds only what is made again when it is needed (so deleting it loses nothing, and nothing in the database changes; it asks first, as every delete does)."
]

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction, the options and the kinds, wrapped to the room.
  var kinds: seq[OptDoc]
  for k in Kind:
    kinds.add OptDoc(names: @[$k], help: plain(kindHelp(k)), arity: aFlag)
  usageOf(
    commandName,
    headOptions,
    cacheSpec().argsDoc,
    room,
    intro,
    sections = @[("kinds", optionLines(kinds, room))],
  )

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch cache ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch cache", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch cache", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  let dir = cacheDir()
  if dir.isNone:
    return failure(g, "nch cache", noCacheDir)
  if p.action == caShow:
    g.show(osOut, ~"the cache is in <file {dir.get}>")
    var cells: seq[seq[string]]
    for k in Kind:
      let u = useOf(dir.get, k)
      cells.add @[
        $k,
        (if u.count == 0: "-" else: count(u.count)),
        (if u.count == 0: "-" else: humanBytes(u.bytes)),
      ]
    g.showAll(
      osOut, ruled(@["kind", "files", "size"], cells, g.room(osOut), right = {1, 2})
    )
    return exitOk
  var would: seq[string]
  for k in p.kinds:
    would.add $k & ": " & describe(useOf(dir.get, k))
  if p.kinds.allIt(useOf(dir.get, it).count == 0):
    g.done(plain("nothing to delete: " & would.join("; ")))
    return exitOk
  let refused = askDelete(g, would.join("; ") & " from " & dir.get, parsed.yOrN)
  if refused.isSome:
    return refused.get
  var what: seq[string]
  for k in p.kinds:
    let u = deleteKind(dir.get, k)
    what.add $k & ": " & describe(u)
  let text = what.join("; ")
  g.log.log(lvInfo, commandName, leDeleted, text & " from " & dir.get)
  sayDeleted(g, "deleted " & text)
  exitOk

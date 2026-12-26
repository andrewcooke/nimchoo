## `nch db`: the database file.  With no arguments it says where it is, how big, and what it holds, table by table
## (`holding.nim`); `--delete` deletes it, and with it the data of every user (the cache, which can be made again, is
## `nch cache`).  It asks first (`core/ask`: `[yN]`; `-y` answers yes, `--no` no; with no terminal and neither, nothing
## is deleted, and a refusal fails).

import std/[options, os, strformat]
import db_connector/db_sqlite
import ../../../core/[access, ask, errors, globals, logfile, tabular]
import ../../library/args/[args, usage]
import ../../library/ui/[pager, style, units]
import ./[given, holding, params, statement, store]

{.push raises: [].}

const commandName* = "db" ## what the user types after `nch`
const headOptions* = hoDb ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch db`, described (for tab completion).
  dbSpec().argsDoc

const intro = @[
  ~"Without options, say where the database is and how big, and what it holds, table by table: the package that owns each, how many rows, how much of the file it takes (with its indexes), the tables it refers to, and the other packages that may read it."
]

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction and the options, wrapped to the room.
  usageOf(commandName, headOptions, dbSpec().argsDoc, room, intro)

proc size(path: string): int64 =
  ## The database file with its journal files.
  for suffix in ["", "-journal", "-wal", "-shm"]:
    try:
      if fileExists(path & suffix):
        result += getFileSize(path & suffix)
    except OSError:
      discard

proc freeSpace(path: string): Option[int64] =
  ## The bytes of deleted rows waiting to be reused or given back; none if there are none or it is unknown.
  try:
    let db = open(path, "", "", "")
    defer:
      db.close()
    let free =
      db.scalar(int64, "pragma freelist_count") * db.scalar(int64, "pragma page_size")
    if free > 0:
      result = some(free)
  except DbError, StoreError:
    discard

proc tablesListed(g: Globals, path: string): Tabled {.raises: [StoreError].} =
  ## What the database at `path` holds: where it is, a table of its tables (with lines: a reference, as the help is),
  ## then a line for the tables of SQLite and SpatiaLite.
  var db: DbConn
  try:
    db = open(path, "", "", "")
  except DbError as e:
    raiseStore(fmt"cannot open {path}: {e.msg}")
  defer:
    try:
      db.close()
    except DbError:
      discard # (it was only read: nothing is lost)
  db.execute("pragma query_only = 1") # (a look: nothing is written)
  let access = g.access
  let h = holding(
    db,
    proc(table: string): Option[string] {.raises: [].} =
      (if access.isNil: none(string) else: access.ownerOf(table)),
  )
  var rows: seq[tabular.Row]
  for t in h.tables:
    var refers: Line
    for k, r in t.refersTo:
      if k > 0:
        refers.add ~", "
      refers.add ~"`{r}`"
    var readers: Line
    if t.owner.isSome and t.owner.get == sharedOwner:
      readers = ~"every package"
    elif not access.isNil:
      for k, r in access.readersOf(t.name):
        if k > 0:
          readers.add ~", "
        readers.add ~"`{r}`"
    rows.add row(
      @[
        ~"`{t.name}`",
        (if t.owner.isSome: ~"`{t.owner.get}`" else: ~"-"),
        plain(count(t.rows)),
        lineOf(humanBytes(t.bytes)),
        (if refers.len == 0: ~"-" else: refers),
        (if readers.len == 0: ~"-" else: readers),
      ]
    )
  var head = ~"<file {path}> ({humanBytes(size(path))}"
  let free = freeSpace(path)
  if free.isSome:
    head.add ~", {humanBytes(free.get)} free"
  head.add ~")"
  result = Tabled(
    before: @[head, ~""],
    table: ruledRows(
      grid(
        @["table", "owner package", "rows", "size", "refers to", "packages with access"],
        rows,
      ),
      g.room(osOut).boundless,
    ),
  )
  if fileExists(scriptPath(path)):
    result.after.add ~""
    result.after.add ~"what was given by hand is also kept in <file {scriptPath(path)}>, as the commands that give it again"
  if h.others > 0:
    result.after.add ~""
    result.after.add ~"and {h.others} tables of SQLite and SpatiaLite and the record of the fragments, {humanBytes(h.othersBytes)}"

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch db ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch db", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch db", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  let path = resolveDbPath(g.dbPath)
  if not fileExists(path):
    g.show(osOut, ~"no database at <file {path}>")
    return exitOk
  if p.action == daShow:
    try:
      g.showTabled(tablesListed(g, path))
    except StoreError as e:
      return failure(g, "nch db", e.msg)
    return exitOk
  let what =
    fmt"the database {path} ({humanBytes(size(path))}) with the data of every user"
  let refused = askDelete(g, what, parsed.yOrN)
  if refused.isSome:
    return refused.get
  try:
    for suffix in ["", "-journal", "-wal", "-shm"]:
      removeFile path & suffix
  except OSError as e:
    return failure(g, "nch db", ~"cannot delete {path}: {e.msg}")
  g.log.log(lvInfo, commandName, leDeleted, fmt"deleted {what}")
  sayDeleted(g, ~"deleted {what}")
  let script = scriptPath(path)
  if fileExists(script):
    g.show(
      osOut,
      ~"what was given by hand (FTHR, landmarks, names ...) is kept in <file {script}>: the next import gives it again",
    )
  exitOk

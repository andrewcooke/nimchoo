## The access rules (core/access.nim) put to work: SQLite's authorizer is asked about every table a statement
## touches while the statement is prepared.  The statement helpers (`statement.nim`) say which package the
## statement was written in, by the file it is written in (worked out when the program is compiled, so it costs
## nothing when it runs); here it is kept for the length of the `prepare` and the authorizer reads it.
##
## The one piece of mutable state this needs is a thread variable for the caller: the authorizer gets nothing but
## the connection's pointer from SQLite, and the statement helpers get nothing but the connection.  It is set
## around a `prepare` and cleared after, so it never outlives one call.

import std/[algorithm, options, os, strutils]
import db_connector/db_sqlite
from db_connector/sqlite3 import set_authorizer, SQLITE_INSERT, SQLITE_OK, SQLITE_READ
import ../../../core/access

{.push raises: [].}

const
  sqliteDeny = 1'i32
  sqliteOk = 0'i32
  # (the codes of sqlite3.h, for the ones that make or change a table)
  actCreateIndex = 1'i32
  actCreateTable = 2'i32
  actCreateTrigger = 7'i32
  actCreateView = 8'i32
  actDelete = 9'i32
  actDropIndex = 10'i32
  actDropTable = 11'i32
  actDropTrigger = 16'i32
  actDropView = 17'i32
  actUpdate = 23'i32
  actAlterTable = 26'i32
  actCreateVtable = 29'i32
  actDropVtable = 30'i32

var
  caller {.threadvar.}: string
    ## the package whose statement is being prepared; "": not checked
  others {.threadvar.}: seq[string]
    ## the other packages that wrote pieces of the statement being prepared (reads are allowed to any of them)
  denial {.threadvar.}: string ## why the authorizer refused the last one
  written {.threadvar.}: seq[string]
    ## the tables the statement being prepared writes directly
  recording {.threadvar.}: bool
    ## whether the tables read are being noted (`startRecording`)
  readTables {.threadvar.}: seq[string] ## the tables read since `startRecording`
  writtenTables {.threadvar.}: seq[string]
    ## the tables written since `startRecording`, by the statements and the triggers they set off

const tableFunctions = ["json_each", "json_tree"]
  ## SQLite's table-valued functions appear to the authorizer as tables, and are not

proc packageOfFile*(file: string): string {.compileTime.} =
  ## The package a source file belongs to: its name is the name of the nearest directory above the file that has
  ## a `package.nim` (dev/PACKAGES.md); "" for a file outside the packages (`core`, the tests).
  var dir = file.parentDir
  while dir.len > 1:
    if fileExists(dir / "package.nim"):
      return dir.lastPathPart
    dir = dir.parentDir

proc authorize(
    user: pointer, action: int32, arg1, arg2, database, trigger: cstring
): int32 {.cdecl, raises: [].} =
  let rules {.cursor.} = cast[Access](user)
  if recording and action == SQLITE_READ and trigger.isNil and not arg1.isNil and
      (database.isNil or $database != "temp") and $arg1 notin readTables and
      not ($arg1).startsWith("sqlite_") and not ($arg1).startsWith("idx_") and
      $arg1 != "spatial_ref_sys" and $arg1 notin tableFunctions:
    readTables.add $arg1
  if recording and action in [SQLITE_INSERT, actUpdate, actDelete] and not arg1.isNil and
      (database.isNil or $database != "temp") and $arg1 notin writtenTables:
    writtenTables.add $arg1
  if caller.len == 0 or not trigger.isNil:
    # (what a trigger does is the database's own business; what is read through a view, named in the same argument,
    # was allowed when the view, read by its name, was)
    return sqliteOk
  if not database.isNil and $database == "temp":
    return sqliteOk
  var table: cstring
  var what: Operation
  case action
  of SQLITE_READ:
    table = arg1
    what = opRead
  of SQLITE_INSERT, actUpdate, actDelete:
    table = arg1
    what = opWrite
    if not table.isNil:
      written.add $table
  of actCreateTable, actDropTable, actCreateVtable, actDropVtable, actCreateView,
      actDropView:
    table = arg1
    what = opDefine
  of actAlterTable, actCreateIndex, actDropIndex:
    table = arg2
    what = opDefine
  of actCreateTrigger, actDropTrigger:
    # (a trigger belongs to the package that made it and may be on any table that package may read)
    table = arg2
    what = opRead
  else:
    return sqliteOk
  if table.isNil:
    return sqliteOk
  let why = rules.refusal(caller, what, $table, written, others)
  if why.isNone:
    return sqliteOk
  case rules.mode
  of amOff:
    sqliteOk
  of amEnforce:
    denial = why.get
    sqliteDeny

proc installAccess*(db: DbConn, rules: Access) {.raises: [].} =
  ## Have SQLite ask `rules` about every statement of this connection.  The connection's owner keeps `rules`
  ## alive for as long as the connection is open.
  if rules != nil and rules.mode != amOff:
    discard set_authorizer(db, authorize, cast[pointer](rules))

proc enter*(package: string, contributors: seq[string] = @[]) {.raises: [].} =
  ## A statement of `package` is about to be prepared; `contributors` wrote pieces of it.
  caller = package
  others = contributors
  denial = ""
  written.setLen 0

proc leave*(): Option[string] {.raises: [].} =
  ## The statement is prepared; why the authorizer refused it, if it did.
  caller = ""
  if denial.len > 0:
    some(denial)
  else:
    none(string)

proc startRecording*() {.raises: [].} =
  ## Note the tables that the statements prepared from now on read (for a test of what a view reads: the authorizer sees
  ## each one).  Only on this thread, and only while the connection has access rules.  What a trigger reads is not noted, and
  ## neither are SQLite's own tables, its table-valued functions (`json_each`), the spatial indexes of SpatiaLite (`idx_sector_route`, read with the table that has the
  ## geometry) and the temporary ones.
  recording = true
  readTables.setLen 0
  writtenTables.setLen 0

proc recordedWrites*(): seq[string] {.raises: [].} =
  ## The tables written since `startRecording` (by what a trigger does too), sorted, each once; the noting goes on.
  writtenTables.sorted

proc stopRecording*(): seq[string] {.raises: [].} =
  ## The tables read since `startRecording`, sorted, each once; the noting stops.
  recording = false
  result = readTables.sorted
  readTables.setLen 0
  writtenTables.setLen 0

## Functions of our own in SQL, registered in every connection (store.nim does it on opening).  These are deterministic, so
## SQLite may use them in an index or evaluate them once, and each gives null for a null argument.
##
## * `fold(text)` is `foldText` (fold.nim): lower case without accents.
## * The grid of cells (geo/cells.nim), so that SQL and Nim cannot compute a cell differently: `cell(lon, lat)`, null for a
##   position that is not on the Earth; `cell_coarse(cell, bits)`, the cell `2^bits` finer ones across that holds it (0 to
##   16); `cell_lon(cell, bits)` and `cell_lat(cell, bits)`, the middle of a cell of that level in degrees; and
##   `cell_dx(cell, bits, radius_m)` and `cell_dy(cell, bits, radius_m)`, how many cells of the level to step east-west and
##   north-south to cover that many metres (`reach`); and `cell_shift(cell, dx, dy)`, the cell that many steps east and north
##   (null if that is off the grid), so that SQL does not need to know how a cell is made of its two numbers.
## * `haversine_m(lon1, lat1, lon2, lat2)` is `geo.haversine`: the distance over the ground in metres.  A level outside 0 to 16, or a negative radius, is an error of the
##   statement, not a null.
##
## A package above `db` may add a function of its own (`sqlFunctionPoint`: an activity's ascent, worked out from its arrays
## when asked), which every session registers when it opens (`store.register`).  Such a function reads the database,
## so it is not deterministic, and it is slow, so what it gives is remembered for the connection's life.

import std/[options, tables]
import db_connector/db_sqlite
import db_connector/sqlite3 as lowlevel
import ../../../core/[errors, extension]
import ../../library/fold/fold
import ../../library/geo/[cells, geo]
import ../../library/lookup/lookup

{.push raises: [].}

proc sqlError(ctx: Pcontext, message: string) =
  result_error(ctx, message.cstring, int32(message.len))

type
  Figure* = proc(db: DbConn, id: int64): Option[float] {.nimcall, raises: [StoreError].}
    ## a figure of the row with that id (an activity's ascent), read from the database; none: it has none

  SqlFunction* = object
    ## A function of SQL written in Nim by a package above `db`: of one whole number, a row's id, giving a number or
    ## null.  Its figures are remembered for as long as the connection is open, so each row's is worked out once
    ## however often a statement asks (to filter, sort, show and total): for a figure that nothing the same
    ## connection writes can change.  A null is not remembered: what the figure is worked out from may come later.
    name*: string ## as SQL calls it (`ascent_m`)
    figure*: Figure

  Remembered* = ref object
    ## A contributed function and the figures it has given, kept alive with the connection (`store.nim`).
    db: DbConn
    figure: Figure
    known: Table[int64, float]

const sqlFunctionPoint* = extensionPoint(SqlFunction, "db/functions")
  ## The functions of SQL that packages above `db` add, registered in every session's connection.

proc rememberedFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  if value_type(args[0]) == SQLITE_NULL:
    result_null(ctx)
    return
  let r = cast[Remembered](user_data(ctx))
  let id = value_int64(args[0])
  var x: Option[float]
  if id in r.known:
    x = some(r.known.must(id))
  else:
    try:
      x = r.figure(r.db, id)
    except StoreError as e:
      sqlError(ctx, e.msg)
      return
    if x.isSome:
      r.known[id] = x.get
  if x.isSome:
    result_double(ctx, x.get)
  else:
    result_null(ctx)

proc remember*(db: DbConn, f: SqlFunction): Remembered {.raises: [StoreError].} =
  ## Make the contributed function known to the connection; what it gives must be kept as long as the connection is open
  ## (SQLite holds a pointer to it).
  result = Remembered(db: db, figure: f.figure)
  if create_function(
    db,
    f.name.cstring,
    1,
    SQLITE_UTF8,
    cast[pointer](result),
    rememberedFunction,
    nil,
    nil,
  ) != SQLITE_OK:
    raiseStore("cannot register the SQL function " & f.name)

proc foldFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  if value_type(args[0]) == SQLITE_NULL:
    result_null(ctx)
    return
  let folded = foldText($value_text(args[0]))
  result_text(
    ctx, folded.cstring, int32(folded.len), cast[Result_func](SQLITE_TRANSIENT)
  )

template anyNull(args: PValueArg, n: int): bool =
  var found = false
  for i in 0 ..< n:
    if value_type(args[i]) == SQLITE_NULL:
      found = true
  found

proc asCell(args: PValueArg, i: int): Cell =
  Cell(value_int64(args[i]))

proc levelArg(ctx: Pcontext, args: PValueArg, i: int, bits: var int): bool =
  ## The level argument, or an error of the statement (false).
  let v = value_int64(args[i])
  if v < 0 or v > maxBits:
    sqlError(ctx, "the level of a cell is 0 to " & $maxBits)
    return false
  bits = int(v)
  true

proc cellFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  if anyNull(args, 2):
    result_null(ctx)
    return
  let c = cellOf(value_double(args[0]), value_double(args[1]))
  if c.isSome:
    result_int64(ctx, int64(c.get))
  else:
    result_null(ctx)

proc cellCoarseFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  if anyNull(args, 2):
    result_null(ctx)
    return
  var bits = 0
  if levelArg(ctx, args, 1, bits):
    result_int64(ctx, int64(coarsen(asCell(args, 0), bits)))

proc cellLonFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  if anyNull(args, 2):
    result_null(ctx)
    return
  var bits = 0
  if levelArg(ctx, args, 1, bits):
    result_double(ctx, centre(asCell(args, 0), bits).lon)

proc cellLatFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  if anyNull(args, 2):
    result_null(ctx)
    return
  var bits = 0
  if levelArg(ctx, args, 1, bits):
    result_double(ctx, centre(asCell(args, 0), bits).lat)

proc reachOf(ctx: Pcontext, args: PValueArg, east: bool) =
  if anyNull(args, 3):
    result_null(ctx)
    return
  var bits = 0
  if not levelArg(ctx, args, 1, bits):
    return
  let radius = value_double(args[2])
  if not (radius >= 0.0):
    sqlError(ctx, "a radius is not negative")
    return
  let steps = reach(asCell(args, 0), bits, radius)
  result_int64(ctx, int64(if east: steps.dx else: steps.dy))

proc cellShiftFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  if anyNull(args, 3):
    result_null(ctx)
    return
  let c = shifted(asCell(args, 0), int(value_int64(args[1])), int(value_int64(args[2])))
  if c.isSome:
    result_int64(ctx, int64(c.get))
  else:
    result_null(ctx)

proc cellDxFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  reachOf(ctx, args, true)

proc cellDyFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  reachOf(ctx, args, false)

proc haversineFunction(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.} =
  if anyNull(args, 4):
    result_null(ctx)
    return
  result_double(
    ctx,
    haversine(
      value_double(args[0]),
      value_double(args[1]),
      value_double(args[2]),
      value_double(args[3]),
    ),
  )

proc registerFunctions*(db: DbConn) {.raises: [StoreError].} =
  ## Make our functions known to the connection.
  type Fn = proc(ctx: Pcontext, n: int32, args: PValueArg) {.cdecl.}
  for (name, arity, fn) in [
    ("fold", 1'i32, Fn(foldFunction)),
    ("cell", 2'i32, Fn(cellFunction)),
    ("cell_coarse", 2'i32, Fn(cellCoarseFunction)),
    ("cell_lon", 2'i32, Fn(cellLonFunction)),
    ("cell_lat", 2'i32, Fn(cellLatFunction)),
    ("cell_shift", 3'i32, Fn(cellShiftFunction)),
    ("cell_dx", 3'i32, Fn(cellDxFunction)),
    ("cell_dy", 3'i32, Fn(cellDyFunction)),
    ("haversine_m", 4'i32, Fn(haversineFunction)),
  ]:
    if create_function(
      db, name.cstring, arity, SQLITE_UTF8 or SQLITE_DETERMINISTIC, nil, fn, nil, nil
    ) != SQLITE_OK:
      raiseStore("cannot register the SQL function " & name)

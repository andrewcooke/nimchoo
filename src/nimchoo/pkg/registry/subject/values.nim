## The values of a subject's things: a figure each thing has (an activity's distance, a climb's gain), declared once by
## the package that knows it (`valuePoint`, naming the subject by its name), from which the commands that list the
## subject make everything about it: a range option (`--distance 40km..`, with `latest~10%` and `previous~10%`), a key
## of `--sort`, a column of the listing and a total on its last line.  So a package adds a figure to a listing without
## editing the command that lists.
##
## A value is SQL over the subject's query (each subject says what its rows are called: `a` the activity, `f` its file);
## its pieces carry the package that wrote them (`db/sqltext`), so the command may run it though it could not read the
## tables it reads.  How a figure is written and read is its quantity's (`ui/quantity`).
##
## A value may be **of one item** (`item`): a ride's time up a climb, which is a figure only once the climb is said.
## Its option takes the item before the range (`--climb-time farellones₂ ..1h50m`), its key of `--sort` takes it after a
## colon (`climb-time:farellones₂`), and the package that knows the items finds the one named (an error if the text
## means none, or more than one).  A thing may have several figures of the item (a climb ridden twice): it is in the
## range if any is, it is sorted by the best of those in the range, and its cell shows those, oldest first.  A command
## uses a value as `Asked`: with its item found and its range, if it was given one.

import std/[options, sequtils, strutils]
import ../../../core/[errors, extension, line, markup, optdoc]
import ../../library/args/args
import ../../library/ui/[quantity, ranges, units]
import ../../resource/db/sqltext
import ../../spine/user/session
import ./sort
export quantity, ranges

{.push raises: [].}

type
  Total* = enum ## How the figures of the things listed are summed up on the last line.
    toSum ## added up (a distance)
    toMax ## the largest (the biggest climb)
    toNone ## not at all

  ItemOf* = object
    ## What a value of one item takes before its range, from the package that knows the items (a climb, of `climbs`).
    metavar*: string ## as the usage shows it: "CLIMB"
    help*: Line
      ## how an item is named: ~"a climb's name as `nch climbs` shows it, or `selected`"
    completion*: Completion ## what the shell offers for it
    find*: proc(st: Session, text: string): int64 {.nimcall, raises: [StoreError].}
      ## the item the text names; a `StoreError` with the sentence to say if it names none, or several (which)
    rows*: proc(item: int64, slot: string): Sql {.nimcall, noSideEffect, raises: [].}
      ## the thing's rows of the item, as written after `from` (`effort e where e.activity_id = a.id and e.sector_id =
      ## :SLOT`): the value's `sql` is the figure of one of them; `slot` names its values uniquely in the query
    at*: Sql ## what orders the rows, oldest first (`e.start_epoch`)

  Value* = object
    subject*: string ## the subject whose things have it ("activities")
    name*: string
      ## what is typed (`--distance RANGE`, `--sort distance`) and the heading of its column
    quantity*: Quantity ## what kind of figure: how it is written and read
    descending*: bool ## the larger is the better: it comes first when sorted
    help*: Line ## what it is: ~"the distance (the device's, else along the positions)"
    first*: Line ## what comes first when sorted: ~"the longest first"
    total*: Total
    shown*: bool
      ## a column of the listing even when not asked about (a value used to filter or sort is one anyway)
    inRide*: bool
      ## in the summary of a ride: the ride's place among the rider's rides and, if it adds up (`toSum`), the rider's
      ## total up to it (a value of the activities, of the whole ride: not of one item)
    strayBelow*: Option[float]
      ## a figure under this is marked (`warn`) in the listing: often a stray recording (0.0 km)
    sql*: Sql
      ## the figure of a thing, in the subject's query (null: it has none); of a value of one item, of one of its rows
    item*: Option[ItemOf] ## what it is of, if it is a value of one item
    tables*: seq[string]
      ## the tables it reads: its `sql`, the functions that calls (`ascent_m`: `ride_ascent`), and its item's `rows` and
      ## `find`; a command that uses it brings their work up to date first (`upkeep/tasks`)

  ValueRange* = object ## A range option of a value, as given.
    value*: Value
    item*: string ## the item as typed (a value of one item); "" for another
    spread*: Spread

  Asked* = object
    ## A value as a command uses it (a range filter, a key of the order, a column): with its item found, if it is of
    ## one, and the range it was given, if it was.
    value*: Value
    item*: Option[int64]
    range*: Option[NumRange]

const valuePoint* = extensionPoint(Value, "subject/values")
  ## The values of the subjects' things: contributed by the packages that know them.

func totalText*(v: Value, x: float, covered, rows: int): Line =
  ## A total on the last line of a list: the figure with its unit, after the value's name unless it is a column always
  ## shown whose unit says what it is (`58,144.3km`, `ascent +718,642m`, `efforts 1,234`), and how many of the
  ## `rows` it is of when some have no figure (`ascent +718,642m (of 1,118)`).
  result = lineOf(written(v.quantity, x))
  if not v.shown or v.quantity == quCount:
    result = plain(v.name.replace('-', ' ') & " ") & result
  if covered < rows:
    result.add span(" (of " & count(covered) & ")")

func totalsTail*(totals: seq[Line]): Line =
  ## The totals as they follow the count on the last line of a list ("; 58,144.3km, 115d10h44m"); nothing for none.
  for k, t in totals:
    result.add span(if k == 0: "; " else: ", ")
    result.add t

func valuesOf*(all: seq[Value], subject: string): seq[Value] =
  ## The values of one subject, in the order of the registry.
  all.filterIt(it.subject == subject)

func unresolvedItem(prefix, slot: string): Sql =
  raiseAssert "a key of a value of one item is resolved before it is used (`resolvedKey`)"

func key*(v: Value): SortKey =
  ## The value as a key of `--sort`; of a value of one item, typed with the item after a colon
  ## (`climb-time:farellones₂`), which is found (`resolvedKey`) before the order is used.
  if v.item.isSome:
    SortKey(
      name: v.name,
      help: v.first,
      descending: v.descending,
      prefixed: true,
      takes: v.item.get.metavar,
      offers: v.item.get.completion,
      valueOf: unresolvedItem,
    )
  else:
    SortKey(
      name: v.name, help: v.first, descending: v.descending, prefixed: false, sql: v.sql
    )

func optionName(v: Value): string =
  ## Its range option: `--distance`.
  "--" & v.name

func synopsis*(v: Value): string =
  ## Its range option as a synopsis writes it: `[--distance RANGE]`, `[--climb-time CLIMB RANGE]`.
  if v.item.isSome:
    "[" & v.optionName & " " & v.item.get.metavar & " RANGE]"
  else:
    "[" & v.optionName & " RANGE]"

func tablesOf*(values: seq[Value], names: seq[string]): seq[string] =
  ## The tables that the values called `names` read, each once.
  for v in values:
    if v.name in names:
      for t in v.tables:
        if t notin result:
          result.add t

func named*(values: seq[Value], option: string): Value =
  ## The value whose range option is `option` (a bug if none is: the options are made from the values).
  for v in values:
    if v.optionName == option:
      return v
  raiseAssert option & " is not the option of a value"

func takeSpread*(v: Value, text: string, into: var Option[Spread]): Problem =
  ## A range (`10km-50km`) or a spread (`42km~2km`, `latest~10%`) of the value: the one reader of every range option.
  let endOf = endParser(v.quantity)
  let units = units(v.quantity)
  if '~' in text:
    let ar = parseAround(text, endOf)
    if ar.isNone:
      return refuse(
        ~"cannot read the {v.name} '{text}' (use {forms(v.quantity)}, latest~10% or previous~10%; {units})"
      )
    into = some(
      if ar.get.byReference:
        Spread(byReference: true, refers: ar.get.refers, tol: ar.get.tol)
      else:
        Spread(byReference: false, range: around(ar.get.centre, ar.get.tol))
    )
  else:
    let r = parseRange(text, endOf)
    if r.isNone:
      if isBackwards(text, endOf):
        return
          refuse(~"the {v.name} range '{text}' is backwards (the smaller end first)")
      return refuse(
        ~"cannot read the {v.name} range '{text}' (use {forms(v.quantity)}, latest~10% or previous~10%; {units})"
      )
    into = some(Spread(byReference: false, range: r.get))
  fine

func rangeHelp(v: Value): Line =
  var filled: Line
  if fill(v.quantity).isSome:
    filled = ~"; a unit left out is filled in, after asking: a bare number as {fill(v.quantity).get.unit}"
  v.help &
    ~": {forms(v.quantity)}; latest~10%, previous~10% (around the figure of the latest or the previous; {units(v.quantity)}" &
    filled & ~")"

func rangeOption*[P](v: Value, take: Apply[P]): Opt[P] =
  ## The range option of a value (`--distance RANGE`), read by `take` (which finds the value by the option's name:
  ## `named`, and reads it with `takeSpread`).
  doAssert v.item.isNone,
    "a value of one item has an option of two values: `itemRangeOption`"
  result = Opt[P](
    names: @[v.optionName],
    arity: aOne,
    apply: take,
    metavar: some("RANGE"),
    help: rangeHelp(v),
  )
  let f = fill(v.quantity)
  if f.isSome:
    result = result.withUnit(f.get.unit, f.get.add)

func itemRangeOption*[P](v: Value, take: ApplyPair[P]): Opt[P] =
  ## The range option of a value of one item (`--climb-time CLIMB RANGE`), read by `take`: the item, then the range.
  doAssert v.item.isSome
  let item = v.item.get
  result = Opt[P](
    names: @[v.optionName],
    arity: aPair,
    applyPair: take,
    metavar: some(item.metavar & " RANGE"),
    help: rangeHelp(v) & ~".  {item.metavar} is " & item.help,
    completion: item.completion,
  )
  let f = fill(v.quantity)
  if f.isSome:
    result = result.withUnit(f.get.unit, f.get.add)

func rangeSql*(figure: Sql, slot: string, r: NumRange): Sql =
  ## " and (FIGURE) between :SLOTLo and :SLOTHi": both ends inclusive, an end not given as far as a figure can go.  (A
  ## thing that has no figure, null, is never in a range.)
  " and (" & figure &
    sqlOf(") between :" & slot & "Lo and :" & slot & "Hi")
    .with(slot & "Lo", r.lo.get(-1e300))
    .with(slot & "Hi", r.hi.get(1e300))

func inRange(a: Asked, slot: string): Sql =
  if a.range.isSome:
    rangeSql(a.value.sql, slot, a.range.get)
  else:
    sqlOf("")

func rowsOf(a: Asked, slot: string): Sql =
  doAssert a.item.isSome, "a value of one item is used with its item"
  a.value.item.get.rows(a.item.get, slot & "Item") & inRange(a, slot)

func figureSql*(a: Asked, slot: string): Sql =
  ## A thing's figure, to sort by or to measure from (`latest~10%`): a value's own; of a value of one item, the best of
  ## its rows of the item (the least, or the most if the larger is better), of those in the range if it has one (null:
  ## none).  `slot` names its values uniquely in the query.
  if a.value.item.isNone:
    return a.value.sql
  let best = if a.value.descending: "max(" else: "min("
  sqlOf("(select " & best) & a.value.sql & ") from " & rowsOf(a, slot) & ")"

func conditionSql*(a: Asked, slot: string): Sql =
  ## True for the things in the value's range (it has one): of a value of one item, those with any row of the item in
  ## it.  (A thing that has no figure, null, is never in a range.)
  doAssert a.range.isSome, "a condition is of a value given a range"
  if a.value.item.isNone:
    sqlOf("1") & rangeSql(a.value.sql, slot, a.range.get)
  else:
    figureSql(a, slot) & " is not null"

func cellSql*(a: Asked, slot: string): Sql =
  ## What a thing's cell shows: a value's figure; of a value of one item, its rows' figures (those in the range, if it
  ## has one), oldest first, as text, separated by spaces (`figures`).
  if a.value.item.isNone:
    return a.value.sql
  sqlOf("(select group_concat(") & a.value.sql & ", ' ' order by " & a.value.item.get.at &
    ") from " & rowsOf(a, slot) & ")"

func figures*(cell: Option[string]): seq[float] =
  ## The figures of a cell of a value of one item (`cellSql`), as SQLite writes them.
  if cell.isSome:
    for w in cell.get.splitWhitespace:
      try:
        result.add parseFloat(w)
      except ValueError:
        raiseAssert "SQLite writes a number that can be read: " & w

func sameAs(a, b: Asked): bool =
  a.value.name == b.value.name and a.item == b.item

func columnsOf*(values: seq[Value], used: seq[Asked]): seq[Asked] =
  ## The columns of a listing: the values shown unless told otherwise, and those `used` (to filter or sort: what was
  ## asked about is seen; the first of a value and item is the one shown, so a filter's range, given first, is kept),
  ## in the order of the registry.
  for v in values:
    if v.item.isNone:
      if v.shown or used.anyIt(it.value.name == v.name):
        result.add Asked(value: v)
    else:
      for u in used:
        if u.value.name == v.name and not result.anyIt(it.sameAs(u)):
          result.add u

func columnsOf*(values: seq[Value], used: seq[string]): seq[Value] =
  ## The columns of a listing whose values are of no item, by the names of those used.
  doAssert values.allIt(it.item.isNone)
  columnsOf(values, values.filterIt(it.name in used).mapIt(Asked(value: it))).mapIt(
    it.value
  )

proc resolvedKey*(
    st: Session, values: seq[Value], by: SortBy, asked: seq[Asked], slot: string
): tuple[by: SortBy, asked: Option[Asked]] {.raises: [StoreError].} =
  ## The key ready to use, and the value it sorts by as asked (none: the key is not a value's, as `start`).  A key of a
  ## value of one item has its item found and its SQL: the best of the thing's figures of it (of those in the range of
  ## `asked`, the filters, if one is of the same value and item).
  result.by = by
  let v = values.filterIt(it.name == by.key.name)
  if v.len == 0:
    return
  if v[0].item.isNone:
    result.asked = some(Asked(value: v[0]))
    return
  var a = Asked(value: v[0], item: some(v[0].item.get.find(st, by.prefix)))
  for f in asked:
    if f.sameAs(a):
      a.range = f.range
  result.by.resolved = some(figureSql(a, slot))
  result.asked = some(Asked(value: a.value, item: a.item))

## The values of a subject's things (dev/values.md): a figure each thing has (an activity's distance, a climb's gain),
## declared once by the package that knows it (`valuePoint`, naming the subject by its name), from which the commands that
## list the subject make everything about it: a range option (`--distance 40km-`, with `latest~10%` and `previous~10%`),
## a key of `--sort`, a column of the listing and a total on its last line.  So a package adds a figure to a listing
## without editing the command that lists.
##
## A value is SQL over the subject's query (each subject says what its rows are called: `a` the activity, `f` its file);
## its pieces carry the package that wrote them (`db/sqltext`), so the command may run it though it could not read the
## tables it reads.  How a figure is written and read is its quantity's (`ui/quantity`).

import std/[options, sequtils]
import ../../../core/[extension, line, markup, optdoc]
import ../../library/args/args
import ../../library/ui/[quantity, ranges]
import ../../resource/db/sqltext
import ./sort
export quantity, ranges

{.push raises: [].}

type
  Total* = enum ## How the figures of the things listed are summed up on the last line.
    toSum ## added up (a distance)
    toMax ## the largest (the biggest climb)
    toNone ## not at all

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
    strayBelow*: Option[float]
      ## a figure under this is marked (`warn`) in the listing: often a stray recording (0.0 km)
    sql*: Sql ## the figure of a thing, in the subject's query; null: it has none

  ValueRange* = object ## A range option of a value, as given.
    value*: Value
    spread*: Spread

const valuePoint* = extensionPoint(Value, "subject/values")
  ## The values of the subjects' things: contributed by the packages that know them.

func valuesOf*(all: seq[Value], subject: string): seq[Value] =
  ## The values of one subject, in the order of the registry.
  all.filterIt(it.subject == subject)

func key*(v: Value): SortKey =
  ## The value as a key of `--sort`.
  SortKey(
    name: v.name, help: v.first, descending: v.descending, prefixed: false, sql: v.sql
  )

func optionName*(v: Value): string =
  ## Its range option: `--distance`.
  "--" & v.name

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

func rangeOption*[P](v: Value, take: Apply[P]): Opt[P] =
  ## The range option of a value (`--distance RANGE`), read by `take` (which finds the value by the option's name:
  ## `named`, and reads it with `takeSpread`).
  var filled: Line
  if fill(v.quantity).isSome:
    filled = ~"; a unit left out is filled in, after asking: a bare number as {fill(v.quantity).get.unit}"
  result = Opt[P](
    names: @[v.optionName],
    arity: aOne,
    apply: take,
    metavar: some("RANGE"),
    help:
      v.help &
      ~": {forms(v.quantity)}; latest~10%, previous~10% (around the figure of the latest or the previous; {units(v.quantity)}" &
      filled & ~")",
  )
  let f = fill(v.quantity)
  if f.isSome:
    result = result.withUnit(f.get.unit, f.get.add)

func rangeSql*(figure: Sql, slot: string, r: NumRange): Sql =
  ## " and (FIGURE) between :SLOTLo and :SLOTHi": both ends inclusive, an end not given as far as a figure can go.  (A thing
  ## that has no figure, null, is never in a range.)
  " and (" & figure &
    sqlOf(") between :" & slot & "Lo and :" & slot & "Hi")
    .with(slot & "Lo", r.lo.get(-1e300))
    .with(slot & "Hi", r.hi.get(1e300))

func columnsOf*(values: seq[Value], used: seq[string]): seq[Value] =
  ## The values a listing shows as columns: those shown unless told otherwise, and those `used` (to filter or sort: what
  ## was asked about is seen), in the order of the registry.
  values.filterIt(it.shown or it.name in used)

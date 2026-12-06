## The keys the climbs are sorted by (`nch climbs --sort`): the values of the climbs (`subject/values`: the gain, the
## length, ... and those of other packages), and the name, each a value of the climb's rows `s` (`segment`) and `c`
## (`climb`).  No `category`: it is made from the gain, so it orders as `gain` does.

import std/[options, sequtils]
import ../../../core/[errors, extension, line, markup]
import ../../resource/db/sqltext
import ../../spine/user/session
import ../../registry/subject/[sort, values]
import ./climbvalues

{.push raises: [].}

const nameKey = SortKey(
  name: "name",
  help: ~"alphabetically",
  prefixed: false,
  sql: sqlOf("nullif(s.name, '') collate nocase"),
)

const defaultClimbOrder* = @[SortBy(key: gainValue().key)] ## the biggest first

func climbValues*(all: seq[Value]): seq[Value] =
  ## The values of the climbs, of those of every subject (`valuePoint`).
  valuesOf(all, "climbs")

proc climbValues*(st: Session): seq[Value] =
  ## The values of the climbs the session's registry has.
  climbValues(st.extensions.get(valuePoint))

func climbKeys*(values: seq[Value]): seq[SortKey] =
  ## The keys of `--sort`: each value, then the name.
  values.mapIt(it.key) & @[nameKey]

func climbKeyWords*(values: seq[Value]): seq[string] =
  ## What completion offers.
  climbKeys(values).mapIt(it.name)

func climbOrderSql*(order: Sorting): Sql =
  ## What follows `order by` in a query of the climbs (`s`): the order, then the biggest, then the number.
  orderSql(order, @[("c.gain_m", true), ("s.id", false)])

proc keptOrderOf*(st: Session, words: seq[string]): Sorting {.raises: [StoreError].} =
  ## The order a selection kept, as words (the default if none).
  if words.len == 0:
    return defaultClimbOrder
  let keys = climbKeys(climbValues(st))
  let order = sortingOf(keys, words)
  if order.isNone:
    raiseStore(sortProblem(keys, words).plainText & " (kept with the climbs selection)")
  order.get

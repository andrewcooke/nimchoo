## The keys a kind of sector is sorted by (`--sort`): the values of the kind (`subject/values`: a climb's gain, length,
## ... and those of other packages), each over the rows `s` (`sector`) and `c` (the kind's table), and the name.

import std/sequtils
import ../../../core/[line, markup]
import ../../resource/db/sqltext
import ../../registry/subject/[sort, values]
import ./kinds

{.push raises: [].}

const nameKey = SortKey(
  name: "name",
  help: ~"alphabetically",
  prefixed: false,
  sql: sqlOf("nullif(s.name, '') collate nocase"),
)

func keysOf*(values: seq[Value]): seq[SortKey] =
  ## The keys of `--sort`: each value, then the name.
  values.mapIt(it.key) & @[nameKey]

func keyWords*(values: seq[Value]): seq[string] =
  ## What completion offers.
  keysOf(values).mapIt(it.name)

func orderSql*(k: SectorKind, order: Sorting): Sql =
  ## What follows `order by` in a query of the sectors of the kind (`s`, `c`): the order, then the kind's own, then
  ## the number.
  orderSql(order, k.natural & @[(column: "s.id", descending: false)])

## The keys the climbs are sorted by (`nch climbs --sort`), each a value of the climb's rows `s` (`segment`) and `c` (`climb`).  No `category`:
## it is made from the gain, so it orders as `gain` does.

import std/sequtils
import ../../../core/markup
import ../../resource/db/sqltext
import ../../registry/subject/sort

{.push raises: [].}

const
  gainKey = SortKey(
    name: "gain",
    help: ~"the most first",
    descending: true,
    prefixed: false,
    sql: sqlOf("c.gain_m"),
  )
  climbKeys* = @[
    gainKey,
    SortKey(
      name: "length",
      help: ~"the longest first",
      descending: true,
      prefixed: false,
      sql: sqlOf("s.length_m"),
    ),
    SortKey(
      name: "gradient",
      help: ~"the steepest first",
      descending: true,
      prefixed: false,
      sql: sqlOf("c.gradient_pct"),
    ),
    SortKey(
      name: "efforts",
      help: ~"the most ridden first",
      descending: true,
      prefixed: false,
      sql: sqlOf("(select count(*) from effort e where e.segment_id = s.id)"),
    ),
    SortKey(
      name: "name",
      help: ~"alphabetically",
      prefixed: false,
      sql: sqlOf("nullif(s.name, '') collate nocase"),
    ),
  ]
  defaultClimbOrder* = @[SortBy(key: gainKey)] ## the biggest first
  climbKeyWords* = climbKeys.mapIt(it.name) ## what completion offers

func climbOrderSql*(order: Sorting): Sql =
  ## What follows `order by` in a query of the climbs (`s`): the order, then the biggest, then the number.
  orderSql(order, @[("c.gain_m", true), ("s.id", false)])

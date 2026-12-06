## The keys the climbs are sorted by (`nch climbs --sort`), each a value of the climb's rows `s` (`segment`) and `c` (`climb`).  No `category`:
## it is made from the gain, so it orders as `gain` does.

import std/sequtils
import ../../../core/markup
import ../../resource/db/sqltext
import ../../registry/subject/sort

{.push raises: [].}

func gainValue(prefix, slot: string): Sql =
  sqlOf("c.gain_m")

func lengthValue(prefix, slot: string): Sql =
  sqlOf("s.length_m")

func gradientValue(prefix, slot: string): Sql =
  sqlOf("c.gradient_pct")

func effortsValue(prefix, slot: string): Sql =
  sqlOf("(select count(*) from effort e where e.segment_id = s.id)")

func nameValue(prefix, slot: string): Sql =
  sqlOf("nullif(s.name, '') collate nocase")

const
  gainKey =
    SortKey(name: "gain", help: ~"the most first", descending: true, value: gainValue)
  climbKeys* = @[
    gainKey,
    SortKey(
      name: "length", help: ~"the longest first", descending: true, value: lengthValue
    ),
    SortKey(
      name: "gradient",
      help: ~"the steepest first",
      descending: true,
      value: gradientValue,
    ),
    SortKey(
      name: "efforts",
      help: ~"the most ridden first",
      descending: true,
      value: effortsValue,
    ),
    SortKey(name: "name", help: ~"alphabetically", value: nameValue),
  ]
  defaultClimbOrder* = @[SortBy(key: gainKey)] ## the biggest first
  climbKeyWords* = climbKeys.mapIt(it.name) ## what completion offers

func climbOrderSql*(order: Sorting): Sql =
  ## What follows `order by` in a query of the climbs (`s`): the order, then the biggest, then the number.
  orderSql(order, @[("c.gain_m", true), ("s.id", false)])

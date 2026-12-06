## The keys the activities are sorted by (`nch activities --sort`), each a value of the activity's row `a`.

import std/[options, strformat]
import ../../../core/[errors, line]
import ../../../core/markup
import ../../resource/db/sqltext
import ../../spine/importer/active
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/sort
import ../../library/fold/fold

{.push raises: [].}

func startValue(prefix, slot: string): Sql =
  sqlOf("a.start_epoch")

func distanceValue(prefix, slot: string): Sql =
  sqlOf("a.distance_m")

func activeValue(prefix, slot: string): Sql =
  sqlOf(activeSql())

func elapsedValue(prefix, slot: string): Sql =
  sqlOf("(a.end_epoch - a.start_epoch)")

func tagValue(prefix, slot: string): Sql =
  ## What follows `PREFIX:` in the activity's tags that have it, the first alphabetically (case and accents aside).
  sqlOf(
    fmt"""(select nullif(min(substr(t.folded, length(:{slot}) + 1)), '') from activity_tag t
            where t.activity_id = a.id and substr(t.folded, 1, length(:{slot})) = :{slot})"""
  )
    .with(slot, foldText(prefix) & ":")

const
  startKey = SortKey(
    name: "start", help: ~"the newest first", descending: true, value: startValue
  )
  activityKeys* = @[
    startKey,
    SortKey(
      name: "distance",
      help: ~"the longest first",
      descending: true,
      value: distanceValue,
    ),
    SortKey(
      name: "active",
      help: ~"the most active time first",
      descending: true,
      value: activeValue,
    ),
    SortKey(
      name: "elapsed",
      help: ~"the most time from start to end first",
      descending: true,
      value: elapsedValue,
    ),
    SortKey(
      name: "tag",
      help: ~"what follows `PREFIX:` in its tag, alphabetically, as `tag:bike`",
      prefixed: true,
      value: tagValue,
    ),
  ]
  defaultActivityOrder* = @[SortBy(key: startKey)] ## the newest first

func activityOrderSql*(order: Sorting, backwards = false): Sql =
  ## What follows `order by` in a query of the activities (`a`): the order, then the newest, then the number.
  orderSql(order, @[("a.start_epoch", true), ("a.id", true)], backwards)

proc keptActivityOrder*(st: Session): Sorting {.raises: [StoreError].} =
  ## The order of the user's selection (the default if none is kept).
  let words = keptOrder(st)
  if words.len == 0:
    return defaultActivityOrder
  let order = sortingOf(activityKeys, words)
  if order.isNone:
    raiseStore(
      sortProblem(activityKeys, words).plainText & " (kept with the selection)"
    )
  order.get

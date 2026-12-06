## The keys the activities are sorted by (`nch activities --sort`): when it started, the values of the activities
## (`subject/values`: the distance, the active time, ... and those of other packages), and what follows a prefix in its
## tags, each a value of the activity's row `a`.

import std/[options, sequtils, strformat]
import ../../../core/[errors, extension, line, markup]
import ../../library/fold/fold
import ../../resource/db/sqltext
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/[sort, values]

{.push raises: [].}

func tagValue(prefix, slot: string): Sql =
  ## What follows `PREFIX:` in the activity's tags that have it, the first alphabetically (case and accents aside).
  sqlOf(
    fmt"""(select nullif(min(substr(t.folded, length(:{slot}) + 1)), '') from activity_tag t
            where t.activity_id = a.id and substr(t.folded, 1, length(:{slot})) = :{slot})"""
  )
    .with(slot, foldText(prefix) & ":")

const
  startKey = SortKey(
    name: "start",
    help: ~"the newest first",
    descending: true,
    prefixed: false,
    sql: sqlOf("a.start_epoch"),
  )
  tagKey = SortKey(
    name: "tag",
    help: ~"what follows `PREFIX:` in its tag, alphabetically, as `tag:bike`",
    prefixed: true,
    valueOf: tagValue,
  )
  defaultActivityOrder* = @[SortBy(key: startKey)] ## the newest first

func activityValues*(all: seq[Value]): seq[Value] =
  ## The values of the activities, of those of every subject (`valuePoint`).
  valuesOf(all, "activities")

proc activityValues*(st: Session): seq[Value] =
  ## The values of the activities the session's registry has.
  activityValues(st.extensions.get(valuePoint))

func activityKeys*(values: seq[Value]): seq[SortKey] =
  ## The keys of `--sort`: the start, each value, the tags.
  @[startKey] & values.mapIt(it.key) & @[tagKey]

func activityOrderSql*(order: Sorting, backwards = false): Sql =
  ## What follows `order by` in a query of the activities (`a`): the order, then the newest, then the number.
  orderSql(order, @[("a.start_epoch", true), ("a.id", true)], backwards)

proc keptActivityOrder*(st: Session): Sorting {.raises: [StoreError].} =
  ## The order of the user's selection (the default if none is kept).
  let words = keptOrder(st)
  if words.len == 0:
    return defaultActivityOrder
  let keys = activityKeys(activityValues(st))
  let order = sortingOf(keys, words)
  if order.isNone:
    raiseStore(sortProblem(keys, words).plainText & " (kept with the selection)")
  order.get

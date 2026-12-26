## The keys the activities are sorted by (`nch activities --sort`): when it started, the values of the activities
## (`subject/values`: the distance, the active time, ... and those of other packages), and what follows a prefix in its
## tags, each a value of the activity's row `a`.

import std/[options, sequtils, strformat]
import ../../../core/[errors, extension, globals, line, markup, optdoc]
import ../../library/fold/fold
import ../../resource/db/sqltext
import ../../spine/importer/describe
import ../../spine/user/session
import ../../registry/subject/[sort, values]
import ./completion

{.push raises: [].}

func tagValue(prefix, slot: string): Sql =
  ## What follows `PREFIX:` in the activity's tags that have it, the first alphabetically.
  sqlOf(
    fmt"""(select nullif(min(substr(t.tag, length(:{slot}) + 1)), '') from tagged t
            where t.activity_id = a.id and substr(t.tag, 1, length(:{slot})) = :{slot})"""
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
  nameKey = SortKey(
    name: "name",
    help: ~"alphabetically, as it is shown: the place, then the name",
    prefixed: false,
    sql: sqlOf("nullif(" & whereSql("a.start_place", "a.name") & ", '') collate nocase"),
  )
  tagKey = SortKey(
    name: "tag",
    help: ~"what follows `PREFIX:` in its tag, alphabetically, as `tag:bike`",
    prefixed: true,
    takes: "PREFIX",
    offers: completesFrom(completeTagPrefixes),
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
  ## The keys of `--sort`: the start, each value, the name, the tags.
  @[startKey] & values.mapIt(it.key) & @[nameKey, tagKey]

proc completeSortKeys*(
    g: Globals, typed: string
): seq[string] {.raises: [StoreError].} =
  ## What the shell offers for a word of `--sort`.
  completeSort(activityKeys(activityValues(g.extensions.get(valuePoint))), g, typed)

func activityOrderSql*(order: Sorting, backwards = false): Sql =
  ## What follows `order by` in a query of the activities (`a`): the order, then the newest, then the number.
  orderSql(order, @[("a.start_epoch", true), ("a.id", true)], backwards)

proc resolvedOrder*(
    st: Session, order: Sorting, asked: seq[Asked] = @[]
): tuple[order: Sorting, used: seq[Asked]] {.raises: [StoreError].} =
  ## The order ready to use (a key of a value of one item has its item found: `values.resolvedKey`, measured in the
  ## range of `asked`, the filters, of the same value and item), and the values it sorts by, as asked (each is a
  ## column).
  let values = activityValues(st)
  for k, by in order:
    let r = resolvedKey(st, values, by, asked, "sort" & $k & "item")
    result.order.add r.by
    if r.asked.isSome:
      result.used.add r.asked.get

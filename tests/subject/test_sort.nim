import std/[options, strutils, unittest]
import nimchoo/core/line
import nimchoo/packages/db/sqltext
import nimchoo/packages/subject/sort

func plainValue(prefix, slot: string): Sql =
  sqlFrom("x.n", "")

func prefixValue(prefix, slot: string): Sql =
  sqlFrom("x.t", "").with(slot, prefix)

const keys = @[
  SortKey(
    name: "size", help: plain("the biggest first"), descending: true, value: plainValue
  ),
  SortKey(
    name: "tag", help: plain("alphabetically"), prefixed: true, value: prefixValue
  ),
]

suite "sort: the keys of --sort":
  test "the words are keys, a prefixed one with its prefix, kept as typed":
    let order = sortingOf(keys, @["SIZE", "tag:bike"])
    check order.isSome and order.get.words == @["size", "tag:bike"]
    check order.get[1].prefix == "bike"
    check sortingOf(keys, @["tag:sport:cycling"]).get[0].prefix == "sport:cycling"

  test "a word that is no key, a prefixed key without a prefix, a prefix on a plain key: refused, saying which":
    for bad in [@["speed"], @["tag"], @["tag:"], @["size:x"], @["size", "speed"]]:
      check sortingOf(keys, bad).isNone
    let why = sortProblem(keys, @["size", "speed"]).plainText
    check "'speed' is not a key" in why and "size tag:PREFIX" in why

  test "the order: each key the better first and none last, then the tie-break; each value its own slot":
    let order = sortingOf(keys, @["size", "tag:a", "tag:b"]).get
    let q = orderSql(order, @[("x.id", false)])
    check q.text ==
      "x.n desc nulls last, x.t asc nulls last, x.t asc nulls last, x.id asc"
    check q.args.len == 2 and q.args[0].name != q.args[1].name
    check orderSql(order, @[("x.id", false)], backwards = true).text ==
      "x.n asc nulls first, x.t desc nulls first, x.t desc nulls first, x.id desc"

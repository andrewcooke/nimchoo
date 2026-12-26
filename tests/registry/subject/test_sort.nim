import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[line, markup, optdoc]
import nimchoo/pkg/resource/db/sqltext
import nimchoo/pkg/registry/subject/sort
import ../../support/testglobals

func prefixValue(prefix, slot: string): Sql =
  sqlFrom("x.t", "").with(slot, prefix)

const keys = @[
  SortKey(
    name: "size",
    help: ~"the biggest first",
    descending: true,
    prefixed: false,
    sql: sqlFrom("x.n", ""),
  ),
  SortKey(
    name: "tag",
    help: ~"alphabetically",
    prefixed: true,
    takes: "KIND",
    offers: Completion(kind: ckWords, words: @["bike", "sport"]),
    valueOf: prefixValue,
  ),
]

suite "sort: the keys of --sort":
  test "the words are keys, a prefixed one with its prefix, as typed":
    let order = sortingOf(keys, @["SIZE", "tag:bike"])
    check order.isSome and order.get.mapIt($it) == @["size", "tag:bike"]
    check order.get[1].prefix == "bike"
    check sortingOf(keys, @["tag:sport:cycling"]).get[0].prefix == "sport:cycling"

  test "a word that is no key, a prefixed key without a prefix, a prefix on a plain key: refused, saying which":
    for bad in [@["speed"], @["tag"], @["tag:"], @["size:x"], @["size", "speed"]]:
      check sortingOf(keys, bad).isNone
    let why = sortProblem(keys, @["size", "speed"]).plainText
    check "'speed' is not a key" in why and "size tag:KIND" in why

  test "completing: the keys, a prefixed one with its colon, and after the colon what it offers":
    let g = testGlobals("")
    check completeSort(keys, g, "") == @["size", "tag:"]
    check completeSort(keys, g, "T") == @["tag:"]
    check completeSort(keys, g, "tag:") == @["tag:bike", "tag:sport"]
    check completeSort(keys, g, "tag:s") == @["tag:sport"]
    check completeSort(keys, g, "size:").len == 0

  test "the order: each key the better first and none last, then the tie-break; each value its own slot":
    let order = sortingOf(keys, @["size", "tag:a", "tag:b"]).get
    let q = orderSql(order, @[("x.id", false)])
    check q.text ==
      "x.n desc nulls last, x.t asc nulls last, x.t asc nulls last, x.id asc"
    check q.args.len == 2 and q.args[0].name != q.args[1].name
    check orderSql(order, @[("x.id", false)], backwards = true).text ==
      "x.n asc nulls first, x.t desc nulls first, x.t desc nulls first, x.id desc"

  test "reversed, each key the worse first, but none still last, and the tie-break as it was":
    let order = sortingOf(keys, @["size", "tag:a"]).get.reversed
    check orderSql(order, @[("x.id", false)]).text ==
      "x.n asc nulls last, x.t desc nulls last, x.id asc"
    check order.reversed.mapIt(it.reversed) == @[false, false]

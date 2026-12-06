## The rides `nch landmarks` asks of the packages above it (src/nimchoo/pkg/reference/names/rides.nim): the answers of every
## contributor joined into one.

import std/unittest
import nimchoo/core/line
import nimchoo/pkg/reference/names/rides

func found(ride: string): Returned =
  Returned(kind: rkFound, at: (lon: 1.0, lat: 2.0), ride: ride)

func missing(why: string): Returned =
  Returned(kind: rkNone, why: plain(why))

suite "the point of return, from every contributor":
  test "the one ride found, whoever found it":
    check combined(@[found("a")]).ride == "a"
    check combined(@[missing("no GPS"), found("b")]).ride == "b"

  test "two rides found is none, as two selected would be":
    let r = combined(@[found("a"), found("b")])
    check r.kind == rkNone and
      r.why.text == "return needs one selected ride, and 2 were found"

  test "none found: the first reason; no contributor: none selected":
    check combined(@[missing("no GPS"), missing("other")]).why.text == "no GPS"
    check combined(@[]).why.text == "return needs one selected ride, and there is none"

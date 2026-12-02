import std/[tables, unittest]
import nimchoo/packages/util/lookup/lookup

suite "lookup: a key that must be there":
  test "the value, to read or to change; a missing key is a bug, not a KeyError":
    var t = {"a": 1}.toTable
    check t.must("a") == 1
    t.mustMut("a") += 1
    check t.must("a") == 2
    expect AssertionDefect:
      discard t.must("b")

import std/[strutils, unittest]
import ../../tools/testrun

suite "testrun: the suites, read from the test files":
  test "plain names are read, in order":
    let r = suitesOf(
      "t.nim",
      "import std/unittest\nsuite \"one: a\":\n  test \"x\":\n    discard\n  suite \"two\":\n",
    )
    check r.names == @["one: a", "two"]
    check r.problems.len == 0

  test "a name that is not a plain literal, or that the filters would read, is a problem":
    let r = suitesOf(
      "t.nim", "suite name:\nsuite \"a {b}\":\nsuite \"a::b\":\nsuite \"a*\":\n"
    )
    check r.names.len == 0
    check r.problems.len == 4
    check r.problems[0].contains("t.nim:1")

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

suite "testrun: the suites a shard did not run":
  test "a suite with a test under its heading ran; one with none, or not printed at all, did not":
    let output =
      "\n[Suite] one\n  [OK] a\n\n[Suite] two\n\n[Suite] three\n  [FAILED] b\n  [SKIPPED] c\n"
    check unrun(output, @["one", "two", "three", "four"]) == @["two", "four"]

  test "a test is counted for the suite whose heading is above it, not for one assigned elsewhere":
    check unrun("[Suite] one\n[Suite] two\n  [OK] a\n", @["one"]) == @["one"]

suite "testrun: what is shown of a shard that failed":
  test "each failed test, from its checkpoints and first failed check; what passed and what the tests printed is not shown":
    let output = """
[Suite] a
usage: nch something
  [OK] fine
some text a test printed
    f: 1
    /x/test_a.nim(3, 5): Check failed: f() == 2
    f() was 1
  [FAILED] wrong
[Suite] b
    Unhandled exception: no such file [IOError]
  [FAILED] raised"""
    check failures(output, 1) ==
      @[
        "FAILED a: wrong", "    f: 1",
        "    /x/test_a.nim(3, 5): Check failed: f() == 2", "    f() was 1",
        "FAILED b: raised", "    Unhandled exception: no such file [IOError]",
      ]
  test "a failure of an unknown kind shows all the test printed":
    check failures("[Suite] a\nsomething odd\n  [FAILED] t", 1) ==
      @["FAILED a: t", "something odd"]
  test "a shard that stopped with no test failed shows the end of its output; one that passed, nothing":
    check failures(
      "[Suite] a\n  [OK] t\nError: unhandled exception: boom [AssertionDefect]", 1
    )[^1] == "Error: unhandled exception: boom [AssertionDefect]"
    check failures("[Suite] a\n  [OK] t", 0).len == 0

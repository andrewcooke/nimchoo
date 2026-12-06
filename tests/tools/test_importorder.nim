## The imports at the top of a module, in one order (tools/importorder.nim): on made-up blocks, and on every file of the
## project, so that an import put in by hand in the wrong place fails here (`nimble fmt` puts it right).

import std/[strutils, unittest]
import ../../tools/importorder
import ../support/sources

proc arrangedIn(file, text: string): string =
  arranged(file, repository, text)

suite "tools: the order of the imports":
  test "std first as one list, then third-party, core, the packages by pgkind, the project, the own package":
    let text = """
## a module
import ./params
import ../../view/map/frames
import ../../library/ui/style
import std/strutils
import ../../../core/globals
import zippy
import std/[os, algorithm]
import ../../library/ui/[line as uiLine, units]
import ../../../registry
from std/unicode import runes, Rune
export style

{.push raises: [].}
"""
    check arrangedIn("src/nimchoo/pkg/activity/climbs/command.nim", text) == """
## a module
import std/[algorithm, os, strutils]
from std/unicode import Rune, runes
import zippy
import ../../../core/globals
import ../../library/ui/[style, units]
import ../../library/ui/line as uiLine
import ../../view/map/frames
import ../../../registry
import ./params
export style

{.push raises: [].}
"""

  test "a statement with a comment stays where it is, with those before it":
    let text = """
import std/os
import ./env # (first)
import ./b
import ./a
"""
    check arrangedIn("tests/support/x.nim", text) == """
import std/os
import ./env # (first)
import ./[a, b]
"""

  test "a statement over several lines is read whole, and what is in order is left as it is":
    let text = """
import
  std/[os,
    strutils]
import nimchoo/core/globals
"""
    check inOrder("tests/x.nim", repository, text)
    check arrangedIn("tests/x.nim", text) == text

  test "only the block at the top: an import further down stays where it is":
    let text = """
import std/strutils
when defined(posix):
  import std/posix
import std/os
"""
    check inOrder("tests/x.nim", repository, text)

  test "every file of the project has its imports in order":
    var wrong: seq[string]
    for dir in ["src", "tests", "tools"]:
      for s in sources(dir):
        if s.path.arrangedHere and not inOrder(s.path, repository, s.text):
          wrong.add s.path
    if wrong.len > 0:
      checkpoint "run `nimble fmt`: " & wrong.join(" ")
    check wrong.len == 0

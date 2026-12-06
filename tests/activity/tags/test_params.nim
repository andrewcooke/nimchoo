## `nch tags`: the command line (src/nimchoo/pkg/activity/tags/params.nim).

import std/[sequtils, strutils, unittest]
import nimchoo/pkg/activity/tags/[params, tag]
import nimchoo/pkg/library/args/args

suite "nch tags: the command line":
  test "no criteria: the selection; --all: everything; --names: a criterion, --within narrows it":
    check parseArgs(@[]).params.scope.kind == tsSelection
    check parseArgs(@["--all"]).params.scope.kind == tsAll
    let m = parseArgs(@["--names", "bike:*", "Sport:*", "--within"]).params.scope
    check m.kind == tsMatching and m.within and
      m.patterns.mapIt($it) == @["bike:*", "Sport:*"]
    check parseArgs(@["--within"]).problem == "`--within` goes with `--names PATTERN...`"
    check parseArgs(@["--all", "--names", "x"]).problem ==
      "`--all` and `--names` cannot be used together"

  test "one action: --add, --delete or --rename":
    check parseArgs(@["--add", "hard", "bike:x"]).params.action.tags.mapIt($it) ==
      @["hard", "bike:x"]
    check parseArgs(@["--names", "x", "--delete"]).params.action.kind == taDelete
    check parseArgs(@["--add", "a", "--delete"]).problem ==
      "`--add` and `--delete` cannot be used together"
    check parseArgs(@["--add", "a b"]).problem.contains("' '")

  test "--rename renames one tag, named whole":
    let r = parseArgs(@["--names", "bike:uk", "--rename", "bike:hybrid"]).params.action
    check r.kind == taRename and $r.old == "bike:uk" and $r.new == "bike:hybrid"
    check parseArgs(@["--rename", "x"]).problem ==
      "`--rename` goes with `--names PATTERN...`"
    check parseArgs(@["--all", "--rename", "x"]).problem ==
      "`--rename` goes with `--names PATTERN...`"
    check parseArgs(@["--names", "bike:*", "--rename", "x"]).problem.contains("one tag")
    check parseArgs(@["--names", "a", "b", "--rename", "x"]).problem.contains("one tag")

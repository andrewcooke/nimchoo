## `nch packages` (src/nimchoo/introspect.nim): its command line and its views.

import std/[options, sequtils, strutils, unittest]
from std/unicode import runeLen
import nimchoo/core/[kinds, registry]
import nimchoo/pkg/library/args/args
import nimchoo/introspect
from nimchoo/registry import allAccess, allFragments, commands, schema
import support/[rooms, styles]

suite "nch packages: the command line":
  test "no arguments is the list; a name is the detail":
    check parseArgs(@[]).params.view == vList
    let f = parseArgs(@["-U", "db", "-B", "climbs", "--table", "effort"]).params
    check f.view == vList and f.filter.uses == some("db") and
      f.filter.usedBy == some("climbs") and f.filter.table == some("effort")
    check parseArgs(@["-L", "1"]).problem.contains("-L")
    check parseArgs(@["--kind", "view"]).params.filter.kind == some(pgkView)
    check parseArgs(@["--kind", "vew"]).problem ==
      "no pgkind is called 'vew' (they are: `library`, `resource`, `format`, `spine`, `reference`, `registry`, `activity`, `view`)"
    check parseArgs(@["--table", "effort", "--points"]).problem ==
      "`--table` does not go with `--points`"
    check parseArgs(@["-U", "db", "climbs"]).problem == "`-U` takes no package"
    let p = parseArgs(@["importer"])
    check p.problem == "" and p.params.view == vDetail and p.params.package == "importer"

  test "the other views":
    check parseArgs(@["--points"]).params.view == vPoints
    let one = parseArgs(@["--point", "plot/frames"]).params
    check one.view == vPoint and one.point == "plot/frames"
    check parseArgs(@["--point"]).problem.contains("--point")
    check parseArgs(@["--point", "plot/frames", "db"]).problem != ""
    check parseArgs(@["--point", "plot/frames", "--points"]).problem != ""
    check parseArgs(@["--dot"]).problem.contains("--dot") # (a tool now: tools/dot.nim)
    check parseArgs(@["--graph"]).problem == "`--graph` needs a package"
    check parseArgs(@["--graph", "db"]).params.view == vTree
    check parseArgs(@["db", "--graph"]).params.root == "db"
    check parseArgs(@["--graph", "--reverse", "db"]).params.reverse

  test "combinations that mean nothing are refused":
    check parseArgs(@["--points", "--graph", "db"]).problem ==
      "`--points` and `--graph` cannot be used together"
    check parseArgs(@["importer", "--points"]).problem == "`--points` takes no package"
    check parseArgs(@["--reverse"]).problem == "`--reverse` goes with `--graph`"
    check parseArgs(@["--graph", "--reverse"]).problem == "`--graph` needs a package"
    check parseArgs(@["a", "b"]).problem == "one package at most"
    check parseArgs(@["--nonesuch"]).problem.len > 0

  test "every option has help and is in the usage, at any width":
    for width in [50, 80, 120]:
      let text = usageText(width).plainText
      for line in text.splitLines:
        if not (line.startsWith("usage: ") or line.startsWith("       nch ")):
          check line.runeLen <= width
      for d in packagesSpec().docs:
        for n in d.names:
          check n in text

  test "the help of --kind gives each pgkind, a line each, with what it is":
    let help = usageText(1000).plainText.splitLines # (wide: no description wraps)
    for k in PgKind:
      checkpoint pgKinds[k].name
      check help.anyIt(
        it.strip.replace("`", "") == pgKinds[k].name & ": " & pgKinds[k].what
      )

suite "nch packages: the commands":
  test "nch provides the command itself; no package may take its name":
    check "packages" in builtinCommands
    check "packages" notin commands.mapIt(it.name)

  test "a misspelt package name is answered with the names it may be, the closest first":
    let names = @["climbs", "calendar", "cache", "names", "naming"]
    check closeNames("clims", names) == @["climbs"]
    check closeNames("Climb", names) ==
      @["climbs"] # (case does not matter; it holds what was typed)
    check closeNames("nme", names)[0] == "names"
    check closeNames("zzz", names).len == 0

## `nch packages` (src/nimchoo/introspect.nim): its command line and its views.

import std/[options, sequtils, strformat, strutils, unittest]
from std/unicode import runeLen
import nimchoo/core/[inventory, kinds, line, manifest, registry]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/ui/laidout
import nimchoo/introspect
import nimchoo/registry as generated
from nimchoo/registry import allAccess, allFragments, commands, schema
import support/[packageworld, rooms, styles]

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

suite "nch packages: the views":
  test "above the list, the kinds of its packages, lowest first, with how many and what each is":
    let lines = summaryOf(world(), 300).whole.texts
    check lines[0].unlinedCells == @["kind", "packages", "what it is"]
    check lines[1 .. 4].mapIt(it.unlinedCells[0 .. 1]) ==
      @[@["library", "1"], @["resource", "1"], @["registry", "1"], @["activity", "1"]]
    check lines[1].unlinedCells[2] ==
      pgKinds[pgkLibrary].what & "; " & pgUses[pgkLibrary].rule
    check lines[5] == "" and lines[6].unlinedCells[0] == "package"
    let viewed =
      summaryOf(world(), 200, PackageFilter(kind: some(pgkRegistry))).whole.texts
    check viewed[1].unlinedCells[0 .. 1] == @["registry", "1"] and viewed[2] == ""

  test "the list shows only the packages the filter keeps":
    let lines = summaryOf(world(), 80, PackageFilter(uses: some("b"))).whole.texts
    check lines.anyIt(it.startsWith("c ")) and not lines.anyIt(it.startsWith("b "))

  test "the detail of a point: each contribution, in order, with where it is made":
    let cells = pointDetailOf(world(), "b/p", 200).whole
    let text = cells.texts.join("\n")
    check cells[0] == @[span("extension point ", "em"), span("b/p", "code")]
    check "b in b/points.nim" in text and "a number" in text and "int" in text
    let rows = cells.texts.filterIt(fmt"packageworld.nim:{contributedAt}" in it)
    check rows.len == 2 and rows.allIt(it.startsWith("c "))
    check world().lookupPoint("b/q").isNone

  test "the summary has a line for each package with what it is for, then what it provides":
    let cells = summaryOf(world(), 200).whole
    let lines = cells.texts
    let top = lines.find("") + 1 # (under the kinds)
    check lines[top].unlinedCells == @["package", "kind", "U/B", "meaning"]
    check not lines.anyIt("│" in it or "─" in it) # (a result: no lines, no rule)
    check lines.anyIt(it.startsWith("b ") and it.unlinedCells[1] == "registry")
      # (its pgkind, beside its name)
    check lines.anyIt(it.startsWith("U/B: how many packages"))
    check lines[top + 1].startsWith("db ")
      # (the lowest layer first, under the headings: db depends on nothing)
    check lines.anyIt(
      it.startsWith("b ") and
        it.endsWith(
          "Package b is for b things.  Defines nch bee and the extension point b/p."
        )
    )
    check lines.anyIt(it.startsWith("c ") and it.endsWith("Contributes to b/p ×2."))
    # (the name of a command is in the style of commands, the rest is not)
    let b = cells.filterIt(it.text.startsWith("b "))[0]
    check b.filterIt(it.styles == @[styleName"code"]).mapIt(it.text) ==
      @["b", "nch bee", "b/p"]
        # (literal text: the package, its command, its extension point)
    check lines.anyIt(it.startsWith("db ") and it.endsWith("Package db is the base."))

  test "the detail of a package":
    let cells = detailOf(world(), "b", 200).whole
    let text = cells.texts.join("\n")
    check cells[0] ==
      @[span("package ", "em"), span("b", "code"), span("  "), span("layer 2", "hide")]
    check "It has a paragraph more, and" in text
      # (what is between ** is in em, without them)
    check cells.anyIt(span("paragraph", "em") in it)
    check "depends on" in text and "a, db" in text
    check "used by" in text and "tb" in text
    check "db: dbt; a: ta" in text # (it may read the tables of a, and of db: by owner)
    check "nch bee - does b things" in text
    check cells.anyIt(
      span("nch bee", "code") in it or span("nch bee", "alt", "code") in it
    ) # (the command in the style of commands)
    check cells.anyIt(span("registry", "em") in it)
      # (the first field: its pgkind, named in em)
    check cells.anyIt(span("src/nimchoo/pkg/b/", "alt", "file") in it)
      # (the second field, the source, on an alternate row: the path in the style of paths, inside alt)
    check cells.anyIt(span("a", "code") in it and span("db", "code") in it)
      # (depends on: the names of packages in their style)
    check "contributed to by" in text and "c ×2" in text
    let c = detailOf(world(), "c", 200).whole.texts.join("\n")
    check "contributes to" in c and fmt"b/p: (packageworld.nim:{contributedAt})" in c
    check cells.anyIt(it.anyIt(it.text == unbroken("b/p") and $it.styles[^1] == "code"))
      # (an extension point in its style)
    check "b/p (variant, in b/points.nim, each a int) - " in text
      # (its ptkind first)
      # (its module, and the type it holds: --points shows no type)

  test "literal text in the documentation is code, also when it is wrapped over lines":
    let cells = detailOf(world(), "b", 60).whole
    let coded = cells.mapIt(it.filterIt(it.isCode).mapIt(it.text).join).join(" ")
    check "a phrase that is long enough to be wrapped over two lines of the detail" in
      coded.splitWhitespace.join(" ")
    check not cells.anyIt(it.text.contains('`'))

  test "the points":
    let cells = pointsOf(world(), 80).whole
    let lines = cells.texts
    check cells.anyIt(span("c", "code") in it)
    check cells.anyIt(span("b/p", "code") in it) # (the name of the point in its style)
    check cells.anyIt(span("b/p", "code") in it)
    check lines[0] == "" and lines[1] == "variant: " & ptKinds[ptkVariant].what
      # (under the name of its ptkind, and what that is)
    check cells[1][0] == span("variant", "em")
    check lines[3].unlinedCells ==
      @["extension point", "defined by", "contributed to by (in order)", "what it is"]
    check not lines.anyIt("│" in it or "─" in it) # (a result: no lines, no rule)
    check lines.anyIt(
      it.startsWith("b/p (in b/points.nim)") and it.unlinedCells[2] == "c ×2"
    ) # (where it is declared, as the name does not say; c adds twice: named once)

suite "nch packages: the views of the real registry":
  let inv = inventoryOf(
    generated.packages, generated.extensions, generated.points, generated.schema
  )

  test "the pgkinds with what each may use, and `user` beside it above the libraries":
    let rows = summaryOf(inv, 1000).whole.texts
    proc row(kind: string): string =
      for r in rows:
        if r.startsWith(kind & " "):
          return r

    check row("library").endsWith("a library uses only libraries") # (no `user`)
    check row("resource").endsWith(
      "only libraries and resources (and user, who a command is for)"
    )
    check row("view").endsWith("spine package (and user, who a command is for)")

  test "the points in a table for each ptkind, in the order of the ptkinds: the reach-ups last":
    var titles: seq[string]
    for line in pointsOf(inv, 200).whole.texts:
      if ptKinds.anyIt(line.startsWith(it.name & ": ")):
        titles.add line
    check titles.len == PtKind.high.ord + 1
    for kind in PtKind:
      check titles[kind.ord].startsWith(ptKinds[kind].name & ": ")
    check inv.points.filterIt(it.kind == ptkReachUp).mapIt(it.name) ==
      @["activities/criteria", "names/rides", "user/has", "user/made"]
        # (the exceptions: each a candidate to remove)

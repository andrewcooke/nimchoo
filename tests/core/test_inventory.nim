## What `nch packages` shows (core/inventory.nim), on made-up packages and on the real registry.

import ../support/rooms
import std/[algorithm, options, sequtils, strformat, strutils, tables, unittest]
import
  nimchoo/core/
    [access, errors, extension, fragment, inventory, line, manifest, registry]
import nimchoo/registry as generated
import ../support/[sources, styles]

const pointP = ExtensionPoint[int](name: "b/p", module: "b/points.nim")

type Named = object
  name*: string

const pointN = ExtensionPoint[Named](name: "b/n", module: "b/points.nim")
const pointF =
  ExtensionPoint[proc(): int {.nimcall.}](name: "b/f", module: "b/points.nim")

proc seven(): int =
  7

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(pointP, 7), contribute(pointP, 8)]

const contributedAt =
  staticRead(currentSourcePath()).splitLines.find(
    "  @[contribute(pointP, 7), contribute(pointP, 8)]"
  ) + 1 ## the line of the calls above, found (formatting moves it)

func frag(name, sql: string): Fragment =
  Fragment(name: name, sql: sql)

proc world(): Inventory {.raises: [].} =
  ## db <- a <- b <- c, with c also naming a (which b implies); b defines a point that c contributes to.
  let packages = @[
    Registered(
      name: "db",
      kind: pgkResource,
      package: Package(),
      summary: "Package db is the base.",
    ),
    Registered(
      name: "a",
      kind: pgkLibrary,
      package: Package(depends: @["db"]),
      summary: "Package a.",
    ),
    Registered(
      name: "b",
      kind: pgkRegistry,
      path: "src/nimchoo/pkg/b/",
      summary: "Package b is for b things.",
      doc:
        "Package b is for b things.\n\nIt has a **paragraph** more, and `a phrase that is long enough to be wrapped over two lines of the detail`.",
      package: Package(
        depends: @["a", "db"],
        defines: @[pointDecl(pointP, ptkVariant, "a number")],
        commands: @[CommandDecl(name: "bee", summary: "does b things")],
      ),
    ),
    Registered(
      name: "c",
      kind: pgkActivity,
      package: Package(depends: @["b", "a", "db"], contributes: contributions),
    ),
  ]
  let fragments = @[
    frag("db/001-x.sql", "create table dbt (x)"),
    frag("a/001-x.sql", "create table ta (x)"),
    frag("b/001-x.sql", "create table tb (x)"),
  ]
  try:
    result = inventoryOf(
      packages, collectExtensions(packages), collectPoints(packages), fragments
    )
  except PackageError as e:
    raiseAssert e.msg

suite "the inventory of packages":
  test "layers, dependents, tables, fragments and commands":
    let inv = world()
    check inv.packages.mapIt(it.name) == @["db", "a", "b", "c"]
    check inv.packages.mapIt(it.layer) == @[0, 1, 2, 3]
    check inv.lookup("db").get.dependents == @["a", "b", "c"]
    check inv.lookup("a").get.tables == @["ta"]
    check inv.lookup("b").get.fragments == @["b/001-x.sql"]
    check inv.lookup("b").get.commands[0].name == "bee"
    check inv.lookup("db").get.name == "db" and inv.lookup("d_B").get.name == "db"
      # (as Nim compares names: case and underscores aside after the first letter)
    check inv.lookup("nope").isNone

  test "who may read a table: the packages that depend on its owner; every package for the tables of db":
    let inv = world()
    let ta = inv.tables.filterIt(it.name == "ta")[0]
    check ta.owner == "a" and ta.readers == @["b", "c"] and not ta.everyone
    check inv.tables.filterIt(it.name == "dbt")[0].everyone

  test "the points: who defines them, and who contributes, in the order used":
    let inv = world()
    check inv.points.len == 1
    let p = inv.points[0]
    check p.name == "b/p" and p.owner == "b" and p.typeName == "int"
    check p.contributors.mapIt(it.package) == @["c", "c"]
    check inv.lookup("c").get.contributes.mapIt(it.point) == @["b/p", "b/p"]

  test "a contribution says where it is made, and what it is when it can":
    let p = world().points[0]
    check p.contributors.allIt(
      it.module == "test_inventory.nim" and it.line == contributedAt
    ) # (the line of `contributions()` above; a file outside the packages is named alone)
    check p.contributors.allIt(it.name.isNone) # (a number has no name)
    check contribute(pointN, Named(name: "x")).name == some("x") # (its `name`)
    check contribute(pointF, seven).name == some("seven") # (a procedure, by its name)
    check contribute(
      pointF,
      proc(): int =
        8,
    ).name.isNone # (an expression says nothing)

  test "the detail of a point: each contribution, in order, with where it is made":
    let cells = pointDetailLines(world(), "b/p", 200)
    let text = cells.texts.join("\n")
    check cells[0] == @[span("extension point ", "em"), span("b/p", "code")]
    check "b in b/points.nim" in text and "a number" in text and "int" in text
    let rows = cells.texts.filterIt(fmt"test_inventory.nim:{contributedAt}" in it)
    check rows.len == 2 and rows.allIt(it.startsWith("c "))
    check world().lookupPoint("b/q").isNone

suite "the filters of the list":
  # (db on layer 0; a uses db; b uses a and db; c uses b, a and db.  Tables: dbt of db, every package reads it; ta of a,
  # which b and c may read; tb of b, which c may read)
  proc kept(f: PackageFilter): seq[string] =
    let inv = world()
    inv.packages.filterIt(inv.keeps(f, it)).mapIt(it.name)

  test "--kind: those of a pgkind":
    check kept(PackageFilter(kind: some(pgkRegistry))) == @["b"]
    check kept(PackageFilter(kind: some(pgkView))).len == 0

  test "-U: those that use a package; -B: those a package uses":
    check kept(PackageFilter()) == @["db", "a", "b", "c"]
    check kept(PackageFilter(uses: some("a"))) == @["b", "c"]
    check kept(PackageFilter(usedBy: some("c"))) == @["db", "a", "b"]
    check kept(PackageFilter(usedBy: some("a"))) == @["db"]
    check kept(PackageFilter(uses: some("c"))).len == 0

  test "--table: those that own the table or may read it":
    check kept(PackageFilter(table: some("ta"))) == @["a", "b", "c"]
    check kept(PackageFilter(table: some("tb"))) == @["b", "c"]
    check kept(PackageFilter(table: some("dbt"))) == @["db", "a", "b", "c"]

  test "together, each narrows the list further":
    check kept(PackageFilter(uses: some("a"), usedBy: some("c"))) == @["b"]
    check kept(PackageFilter(table: some("tb"), usedBy: some("c"))) == @["b"]
    let lines = summaryLines(world(), 80, PackageFilter(uses: some("b"))).texts
    check lines.anyIt(it.startsWith("c ")) and not lines.anyIt(it.startsWith("b "))

suite "the views":
  test "the summary has a line for each package with what it is for, then what it provides":
    let cells = summaryLines(world(), 200)
    let lines = cells.texts
    check lines[0].startsWith("package") and "meaning" in lines[0] and
      " │ kind     │ U/B │ " in lines[0]
    check lines.anyIt(it.startsWith("b ") and " │ registry │ " in it)
      # (its pgkind, beside its name)
    check lines[1].startsWith("────") and "┼" in lines[1]
      # (the rule under the headings)
    check lines.anyIt(it.startsWith("U/B: how many packages"))
    let named = lines.filterIt(
      it.len > 0 and it[0].isAlphaAscii and not it.startsWith("package") and
        ":" notin it[0 .. min(2, it.high)] and "│" in it
    )
    check named.len > 0 and named[0].startsWith("db ")
      # (the lowest layer first: db depends on nothing)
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
    let cells = detailLines(world(), "b", 200)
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
    let c = detailLines(world(), "c", 200).texts.join("\n")
    check "contributes to" in c and fmt"b/p: (test_inventory.nim:{contributedAt})" in c
    check cells.anyIt(it.anyIt(it.text == unbroken("b/p") and $it.styles[^1] == "code"))
      # (an extension point in its style)
    check "b/p (variant, in b/points.nim, each a int) - " in text
      # (its ptkind first)
      # (its module, and the type it holds: --points shows no type)

  test "literal text in the documentation is code, also when it is wrapped over lines":
    let cells = detailLines(world(), "b", 60)
    let coded = cells.mapIt(it.filterIt(it.isCode).mapIt(it.text).join).join(" ")
    check "a phrase that is long enough to be wrapped over two lines of the detail" in
      coded.splitWhitespace.join(" ")
    check not cells.anyIt(it.text.contains('`'))

  test "the points":
    let cells = pointLines(world(), 80)
    let lines = cells.texts
    check cells.anyIt(span("c", "code") in it)
    check cells.anyIt(span("b/p", "code") in it) # (the name of the point in its style)
    check cells.anyIt(span("b/p", "code") in it)
    check lines[0] == "" and lines[1] == "variant: " & ptKinds[ptkVariant].what
      # (under the name of its ptkind, and what that is)
    check cells[1][0] == span("variant", "em")
    check lines[3].startsWith("extension point") and
      "contributed to by (in order)" in lines[3]
    check lines[4].startsWith("─") and "┼" in lines[4]
    check lines.anyIt(it.startsWith("b/p (in b/points.nim)") and " │ c ×2 " in it)
      # (where it is declared, as the name does not say; c adds twice: named once)

suite "the graphs":
  test "the tree of what a package depends on, breadth first: each package once, where it is first needed":
    check treeLines(world(), "c").mapIt(it.prefix & it.name) ==
      @["c", "├── a", "├── b", "└── db"]
        # (c uses a, b and db itself: all three are directly under it, and nothing is left under a or b)

  test "the tree of what depends on a package":
    check treeLines(world(), "a", reverse = true).mapIt(it.prefix & it.name) ==
      @["a", "├── b", "└── c"]
    check treeLines(world(), "a", reverse = true)[1] == ("├── ", "b")

  test "a package with nothing under it is a single line":
    check treeLines(world(), "db") == @[("", "db")]

suite "the real registry":
  let inv = inventoryOf(
    generated.packages, generated.extensions, generated.points, generated.schema
  )

  test "every package is there, after the packages it depends on, in a higher layer":
    check inv.packages.len == generated.packages.len
    for p in inv.packages:
      for d in p.depends:
        check inv.lookup(d).get.layer < p.layer
        check p.name in inv.lookup(d).get.dependents

  test "a tree draws each package once":
    for p in inv.packages:
      let names = treeLines(inv, p.name).mapIt(it.name)
      check names.deduplicate.len == names.len

  test "every table has an owner that is a package":
    for t in inv.tables:
      check inv.lookup(t.owner).isSome

  test "the points of the registry are all listed, with their contributors":
    check inv.points.len == generated.points.len
    check inv.points.anyIt(
      it.name == "importer/after" and it.contributors.anyIt(it.package == "selection")
    )

  test "each contribution of the registry is where it says: a call to `contribute` in that file, at that line":
    var files: Table[string, seq[string]]
    for f in sources("src/nimchoo/pkg"):
      files[f.path.replace("src/nimchoo/pkg/", "")] = f.text.splitLines
    var seen = 0
    for pt in inv.points:
      for c in pt.contributors:
        check c.module in files
        if c.module in files:
          let lines = files[c.module]
          check c.line in 1 .. lines.len and "contribute(" in lines[c.line - 1]
          inc seen
    check seen > 40

  test "every call to `contribute` names its point's constant, which ends in `Point` (so a grep finds them all)":
    var calls = 0
    for f in sources("src/nimchoo/pkg"):
      var at = f.text.find("contribute(")
      while at >= 0:
        var k = at + "contribute(".len
        while f.text[k] in Whitespace:
          inc k
        var point = ""
        while f.text[k] in IdentChars + {'.'}:
          point.add f.text[k]
          inc k
        checkpoint f.path & ": contribute(" & point
        check point.endsWith("Point")
        inc calls
        at = f.text.find("contribute(", k)
    check calls > 30 # (39 on 2026-12-06: the loops make more contributions than calls)

  test "the points in a table for each ptkind, in the order of the ptkinds: the reach-ups last":
    var titles: seq[string]
    for line in pointLines(inv, 200).texts:
      if ptKinds.anyIt(line.startsWith(it.name & ": ")):
        titles.add line
    check titles.len == PtKind.high.ord + 1
    for kind in PtKind:
      check titles[kind.ord].startsWith(ptKinds[kind].name & ": ")
    check inv.points.filterIt(it.kind == ptkReachUp).mapIt(it.name) ==
      @["activities/criteria", "names/rides", "user/has"]
        # (the exceptions: each a candidate to remove, `dev/review-6/plan.md`, 4b)

  test "each package does what its pgkind says (the directory it is in is a claim, checked)":
    for p in inv.packages:
      checkpoint p.name & " is a " & pgKinds[p.kind].name
      case p.kind
      of pgkLibrary:
        check p.tables.len == 0 and p.commands.len == 0 and p.defines.len == 0 and
          p.contributes.len == 0
      of pgkView:
        check p.tables.len == 0 and p.defines.len > 0 and
          p.defines.allIt(it.kind == ptkPresentation)
      of pgkActivity:
        check p.tables.len > 0 or p.commands.len > 0
      of pgkResource, pgkFormat, pgkSpine, pgkReference, pgkRegistry:
        discard
          # (what they are is not in what a package declares: the directory says it)

  test "every pgkind has packages, and each package one":
    for k in PgKind:
      check inv.packages.anyIt(it.kind == k)

suite "the inventory and the access model say the same":
  test "who may read each table of the real registry is what `nch db` shows":
    let inv = inventoryOf(
      generated.packages, generated.extensions, generated.points, generated.schema
    )
    for t in inv.tables:
      if not t.everyone:
        check t.readers == generated.allAccess.readersOf(t.name).sorted

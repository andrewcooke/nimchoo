## What `nch packages` knows (core/inventory.nim), on made-up packages and on the real registry.

import std/[algorithm, options, sequtils, strutils, tables, unittest]
import nimchoo/core/[access, extension, inventory, manifest]
import nimchoo/registry as generated
import ../support/[packageworld, rooms, sources]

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
      it.module == "packageworld.nim" and it.line == contributedAt
    ) # (the line of `contributions()` above; a file outside the packages is named alone)
    check p.contributors.allIt(it.name.isNone) # (a number has no name)
    check contribute(pointN, Named(name: "x")).name == some("x") # (its `name`)
    check contribute(pointF, seven).name == some("seven") # (a procedure, by its name)
    check contribute(
      pointF,
      proc(): int =
        8,
    ).name.isNone # (an expression says nothing)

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
      it.name == "importer/after" and it.contributors.anyIt(it.package == "activities")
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
        let activityDependents =
          inv.packages.filterIt(it.kind == pgkActivity and it.name in p.dependents)
        check p.tables.len > 0 or p.commands.len > 0 or activityDependents.len > 0
          # (shared code about rides: another activity package uses it)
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

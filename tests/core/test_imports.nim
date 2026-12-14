## The rule about imports (dev/PACKAGES.md, "Layout and rules" 4), on made-up trees and on the real one; and the rules of
## the pgkinds (`core/kinds.pgUses`), on every declared dependency.

import std/[options, os, sequtils, strutils, tables, unittest]
import nimchoo/core/[kinds, ownership]
import nimchoo/registry as generated
import ../support/[importgraph, sources]

func ruleBroken(user, used: PgKind, usedName: string): Option[string] =
  ## The rule (`kinds.pgUses`) that a package of pgkind `user` breaks by using `usedName`, of pgkind `used`; none if it
  ## may.
  if used in pgUses[user].may or (usedName == contextPackage and user != pgkLibrary):
    none(string)
  else:
    some(pgUses[user].rule)

proc tree(files: openArray[(string, string)]): Table[string, string] =
  for (path, text) in files:
    result[path] = text

proc found(v: seq[Violation]): seq[string] =
  v.mapIt(it.file & " -> " & it.imports)

suite "reading import lines":
  test "the forms of import":
    check importedNames("import std/os\nimport ../a/b, ./c\nimport ../d/[e, f as g]\n") ==
      @["std/os", "../a/b", "./c", "../d/e", "../d/f"]

  test "a list over several lines, with comments":
    check importedNames(
      "import\n  a, # why\n  b/[c,\n    d]\n#[ import x ]#\nlet y = 1\n"
    ) == @["a", "b/c", "b/d"]

  test "from, except and as":
    check importedNames("from ../a import b\nimport ../c except d\nimport ../e as f\n") ==
      @["../a", "../c", "../e"]

  test "an import in the middle of a line or indented is not read":
    check importedNames("let s = \"import x\"\nwhen true:\n  import std/posix\n").len ==
      0

suite "the rule about packages":
  let depends = {"b": @["a"], "a": @[], "c": @[]}.toTable

  test "a package may import itself, core, its dependencies and the libraries":
    let t = tree {
      "core/x.nim": "import std/os",
      "packages/a/package.nim": "",
      "packages/a/one.nim": "import ./two, ../../core/x, std/os, std/strutils",
      "packages/a/two.nim": "",
      "packages/g/b/package.nim": "",
      "packages/g/b/three.nim": "import ../../a/one",
    }
    check violations(t, depends).found == newSeq[string]()

  test "a package may not import one it does not depend on":
    let t = tree {
      "packages/a/package.nim": "",
      "packages/a/one.nim": "import ../c/four",
      "packages/c/package.nim": "",
      "packages/c/four.nim": "",
    }
    let v = violations(t, depends)
    check v.found == @["packages/a/one.nim -> packages/c/four.nim"]
    check "'a' does not declare a dependency on 'c'" in v[0].why

  test "dependencies are one way":
    let t = tree {
      "packages/a/package.nim": "",
      "packages/a/one.nim": "import ../b/three",
      "packages/b/package.nim": "",
      "packages/b/three.nim": "",
    }
    check violations(t, depends).found == @[
      "packages/a/one.nim -> packages/b/three.nim"
    ]

  test "core imports no package":
    let t = tree {
      "core/x.nim": "import ../packages/a/one",
      "packages/a/package.nim": "",
      "packages/a/one.nim": "",
    }
    check violations(t, depends).found == @["core/x.nim -> packages/a/one.nim"]

  test "a file in a subdirectory of a package belongs to the package":
    let t = tree {
      "packages/a/package.nim": "",
      "packages/a/sub/deep.nim": "import ../one",
      "packages/a/one.nim": "",
    }
    check violations(t, depends).found == newSeq[string]()

  test "a package may not import a module that is outside the packages":
    let t = tree {
      "packages/a/package.nim": "",
      "packages/a/one.nim": "import ../../errors",
      "errors.nim": "",
      "old/thing.nim": "import ../packages/c/four",
      "packages/c/package.nim": "",
      "packages/c/four.nim": "",
    }
    check violations(t, depends).found == @["packages/a/one.nim -> errors.nim"]

suite "the database library":
  test "only db and core may import db_connector":
    let t = tree {
      "core/f.nim": "import db_connector/db_sqlite",
      "pkg/resource/db/package.nim": "",
      "pkg/resource/db/store.nim":
        "import db_connector/db_sqlite\nfrom db_connector/sqlite3 import step",
      "packages/a/package.nim": "",
      "packages/a/one.nim": "import std/os, db_connector/db_sqlite",
      "packages/a/two.nim": "import ../resource/db/store",
    }
    check rawDatabaseImports(t) == @["packages/a/one.nim"]

suite "the packages of nimchoo":
  test "every import in a package or in core follows the rule":
    var t: Table[string, string]
    for s in sources("src/nimchoo"):
      t[s.path.relativePath("src/nimchoo")] = s.text
    var depends: Table[string, seq[string]]
    for p in generated.packages:
      depends[p.name] = p.package.depends
    let bad = violations(t, depends)
    check bad.mapIt(it.file & " imports " & it.imports & ": " & it.why) ==
      newSeq[string]()

  test "every dependency a package declares follows the rule of its pgkind (core/kinds)":
    var kindOf: Table[string, PgKind]
    for p in generated.packages:
      kindOf[p.name] = p.kind
    var bad: seq[string]
    for p in generated.packages:
      for d in p.package.depends:
        let why = ruleBroken(p.kind, kindOf[d], d)
        if why.isSome:
          bad.add p.name & " (" & pgKinds[p.kind].name & ") uses " & d & " (" &
            pgKinds[kindOf[d]].name & "): " & why.get
    check bad == newSeq[string]()

  test "no file outside db and core imports db_connector (db re-exports the types)":
    var t: Table[string, string]
    for s in sources("src/nimchoo"):
      t[s.path.relativePath("src/nimchoo")] = s.text
    check rawDatabaseImports(t) == newSeq[string]()

  test "every dependency a package declares is used: it imports the package, or its SQL names one of its tables":
    var t: Table[string, string]
    for s in sources("src/nimchoo", [".nim", ".sql"]):
      t[s.path.relativePath("src/nimchoo")] = s.text
    var depends: Table[string, seq[string]]
    for p in generated.packages:
      depends[p.name] = p.package.depends
    var tables: Table[string, seq[string]]
    for table, owner in tableOwners(generated.allFragments):
      tables.mgetOrPut(owner, @[]).add table
    check unusedDepends(t, depends, tables) == newSeq[string]()

suite "the rules of the pgkinds":
  test "a library uses libraries; a resource no data; a view no activity, format, reference or spine package":
    check ruleBroken(pgkLibrary, pgkLibrary, "geo").isNone
    check ruleBroken(pgkLibrary, pgkResource, "db").get ==
      "a library uses only libraries"
    check ruleBroken(pgkResource, pgkResource, "db").isNone
    check ruleBroken(pgkResource, pgkFormat, "fit").isSome
    check ruleBroken(pgkView, pgkRegistry, "subject").isNone
    for k in [pgkFormat, pgkSpine, pgkReference, pgkActivity]:
      check ruleBroken(pgkView, k, "x").isSome
    check ruleBroken(pgkActivity, pgkView, "map").isNone
      # (contributing to a view's point)

  test "the user is context: any package above the libraries may use it":
    check ruleBroken(pgkView, pgkSpine, contextPackage).isNone
    check ruleBroken(pgkResource, pgkSpine, contextPackage).isNone
    check ruleBroken(pgkLibrary, pgkSpine, contextPackage).isSome
    check ruleBroken(pgkView, pgkSpine, "importer").isSome

  test "a pgkind with a rule says it in words":
    for k in PgKind:
      check (pgUses[k].may == {PgKind.low .. PgKind.high}) == (pgUses[k].rule.len == 0)

suite "declared and not used":
  test "a dependency neither imported nor read in SQL is found; one read in SQL is not":
    let t = tree {
      "packages/a/package.nim": "",
      "packages/a/one.nim": "",
      "packages/b/package.nim": "",
      "packages/b/two.nim": "import ../a/one",
      "packages/c/package.nim": "",
      "packages/c/three.nim": "let q = \"select x from ta join tb\"",
      "packages/d/package.nim": "",
    }
    let depends = {"a": @[], "b": @["a", "c"], "c": @["a"], "d": @["a"]}.toTable
    let tables = {"a": @["ta"]}.toTable
    check unusedDepends(t, depends, tables) == @["b -> c", "d -> a"]

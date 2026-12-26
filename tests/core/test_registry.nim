## The ordering of packages (core/registry.nim) and the generator of the registry (tools/genregistry.nim).

import std/[algorithm, options, os, sequtils, strutils, unittest]
import nimchoo/core/[errors, extension, globals, line, manifest, registry]
import nimchoo/pkg/spine/importer/steps
import nimchoo/pkg/registry/upkeep/upkeep
import nimchoo/registry as generated
import ../../tools/genregistry
import ../support/sources

func pkg(name: string, depends: varargs[string]): Registered =
  Registered(name: name, package: Package(depends: @depends))

func names(ps: seq[Registered]): seq[string] =
  ps.mapIt(it.name)

func names(cs: seq[CommandDecl]): seq[string] =
  cs.mapIt(it.name)

suite "the order of packages":
  test "each package comes after the packages it depends on":
    let ordered = inDependencyOrder(@[pkg("c", "b"), pkg("b", "a"), pkg("a"), pkg("d")])
    check ordered.names == @["a", "b", "c", "d"]

  test "packages that depend on nothing in common are in the order of their names":
    check inDependencyOrder(@[pkg("zed"), pkg("alpha"), pkg("mid", "zed")]).names ==
      @["alpha", "zed", "mid"]

  test "a dependency may be spelt as Nim spells the same name (case after the first letter, underscores)":
    check inDependencyOrder(@[pkg("user_data", "fOld"), pkg("fold")]).names ==
      @["fold", "user_data"]

  test "a package that depends on one that is not there is refused, naming both":
    expect PackageError:
      discard inDependencyOrder(@[pkg("a", "nowhere")])
    try:
      discard inDependencyOrder(@[pkg("a", "nowhere")])
    except PackageError as e:
      check "'a' depends on 'nowhere'" in e.msg

  test "a cycle is refused, and the message gives it":
    try:
      discard
        inDependencyOrder(@[pkg("a", "b"), pkg("b", "c"), pkg("c", "a"), pkg("d")])
      fail()
    except PackageError as e:
      check "a -> b -> c -> a" in e.msg

  test "a package that depends on itself is a cycle":
    expect PackageError:
      discard inDependencyOrder(@[pkg("a", "a")])

  test "a name used twice is refused, even if the spellings differ":
    expect PackageError:
      discard inDependencyOrder(@[pkg("user_data"), pkg("userData")])

func provides(name: string, commands: varargs[string]): Registered =
  let run = proc(g: Globals, args: seq[string]): int {.nimcall, raises: [].} =
    0
  var p = Package()
  for c in commands:
    p.commands.add CommandDecl(name: c, summary: "does " & c, run: run)
  Registered(name: name, package: p)

suite "the commands of the packages":
  test "an option before the command that it does not read is refused: --user where no one user is, --db where no database":
    func named(name: string): CommandDecl =
      generated.commands.filterIt(it.name == name)[0]

    check named("users").unread(false, true) == some("--user")
    check named("landmarks").unread(true, true).isNone
      # (the landmarks are everybody's, but `return` is of one user)
    check named("db").unread(false, true) == some("--user")
    check named("fit").unread(true, false) == some("--db")
    check named("log").unread(false, true) == some("--user")
    check named("activities").unread(true, true).isNone
    check generated.commands.allIt(it.unread(false, false).isNone)
  test "all of them, by name":
    check collectCommands(@[provides("a", "zed", "alpha"), provides("b", "mid")]).mapIt(
      it.name
    ) == @["alpha", "mid", "zed"]

  test "a name two packages share is refused, naming both":
    try:
      discard collectCommands(@[provides("a", "x"), provides("b", "x")])
      fail()
    except PackageError as e:
      check "'x'" in e.msg and "'a'" in e.msg and "'b'" in e.msg

  test "what nch runs with no command is one package's: none, or two, is refused, naming them":
    let run = proc(g: Globals): int {.nimcall, raises: [].} =
      7
    proc alone(name: string): Registered =
      result = provides(name)
      result.package.alone = some(AloneDecl(run: run))

    check collectAlone(@[provides("a"), alone("b")]).run(Globals()) == 7
    for packages in [@[provides("a")], @[alone("a"), alone("b")]]:
      try:
        discard collectAlone(packages)
        fail()
      except PackageError as e:
        check "no command" in e.msg and
          "(" & packages.filterIt(it.package.alone.isSome).mapIt(it.name).join(", ") &
          ")" in e.msg
    check generated.alone.run != nil
  test "the usage list has an entry for every command, in order, with its summary":
    let docs = commandDocs(
      collectCommands(@[provides("a", "zed", "alpha"), provides("b", "mid")])
    )
    check docs.mapIt(it.names[0]) == @["alpha", "mid", "zed"]
    check docs[0].help.plainText == "does alpha"
  test "each package says where it is: its directory, which holds its package.nim":
    let top = currentSourcePath().parentDir.parentDir.parentDir
    for p in generated.packages:
      check p.path.startsWith("src/nimchoo/pkg/") and p.path.endsWith("/")
      check fileExists(top / p.path / "package.nim")
      check p.path.endsWith("/" & p.name & "/")

  test "the commands of nimchoo have names and summaries, and fit is there and runs":
    let names = generated.commands.names
    check names.len == names.deduplicate.len
    for c in generated.commands:
      check c.name.len > 0 and c.summary.len > 0 and c.run != nil
    check "fit" in names
    let fit = generated.commands.filterIt(it.name == "fit")[0]
    check fit.run(Globals(), @["--help"]) == 0

suite "the generated registry":
  let source = "src" / "nimchoo"

  test "the registry on disk is the one the generator would write, formatted":
    check readFile(source / "registry.nim") ==
      formatted(registryText(findPackages(source / "pkg")))

  test "the packages in the registry are the packages on disk, in dependency order":
    check generated.packages.names.sorted ==
      findPackages(source / "pkg").mapIt(it.name).sorted

  test "a package inside a package is refused":
    let root = getTempDir() / "nch-test-genregistry"
    removeDir root
    createDir root / "library" / "a" / "b"
    writeFile(root / "library" / "a" / "package.nim", "## A.\n")
    writeFile(root / "library" / "a" / "b" / "package.nim", "## B.\n")
    defer:
      removeDir root
    expect ValueError:
      discard findPackages(root)

  test "a package's pgkind is the directory it is in, directly":
    let root = getTempDir() / "nch-test-genregistry2"
    removeDir root
    createDir root / "view" / "a"
    writeFile(
      root / "view" / "a" / "package.nim",
      "## Package a.\n##\n## More.\n\nconst x = 1\n",
    )
    defer:
      removeDir root
    check findPackages(root) ==
      @[
        Found(
          name: "a",
          kind: pgkView,
          importPath: "pkg/view/a/package",
          doc: "Package a.\n\nMore.",
        )
      ]

  test "a package anywhere else is refused, saying where it should be":
    for wrong in [@["group", "a"], @["a"], @["view", "group", "a"]]:
      let root = getTempDir() / "nch-test-genregistry5"
      removeDir root
      createDir root / wrong.join("/")
      writeFile(root / wrong.join("/") / "package.nim", "## Package a.\n")
      try:
        discard findPackages(root)
        check false
      except ValueError as e:
        checkpoint e.msg
        check "is not directly under the directory of its pgkind" in e.msg and
          "/PGKIND/a/" in e.msg and "library, resource" in e.msg
      removeDir root

  test "the documentation of a package is the ## comment at the top of its package.nim":
    check docOf("## One.\n##\n## Two.\nimport x\n## not this\n") == "One.\n\nTwo."
    check docOf("\n\n## After blank lines.\n") == "After blank lines."
    check docOf("##no space\n##  two spaces\n") == "no space\n two spaces"
    check docOf("import x\n## not at the top\n") == ""
    check docOf("") == ""
    check summaryOf("First.\n\nRest.") == "First."

  test "a package without documentation is refused, with what to write and an example":
    let root = getTempDir() / "nch-test-genregistry3"
    removeDir root
    createDir root / "library" / "fresh"
    writeFile(
      root / "library" / "fresh" / "package.nim", "import x\nconst package* = 1\n"
    )
    defer:
      removeDir root
    try:
      discard findPackages(root)
      check false
    except ValueError as e:
      let m = e.msg
      check "package 'fresh' has no documentation" in m
      check "fresh/package.nim" in m
      check "must start with a `##` comment" in m
      check "one-line summary" in m and "For example" in m and
        "    ## What `fresh` is for" in m
      check "library/fold/package.nim" in m # (a model to look at)

  test "a first line too long to be a summary is refused, and the message says how to fix it":
    let root = getTempDir() / "nch-test-genregistry4"
    removeDir root
    createDir root / "library" / "wordy"
    writeFile(
      root / "library" / "wordy" / "package.nim", "## " & repeat("long ", 30) & "\n"
    )
    defer:
      removeDir root
    try:
      discard findPackages(root)
      check false
    except ValueError as e:
      check "package 'wordy'" in e.msg and "at most 100" in e.msg
      check "blank `##` line" in e.msg

  test "the registry text has the front page, and reads each package's documentation from its file":
    let text = registryText(
      @[
        Found(
          name: "bee",
          importPath: "packages/bee/package",
          doc: "Bees.\n\nMore about bees.",
        ),
        Found(name: "ant", importPath: "packages/util/ant/package", doc: "Ants."),
      ]
    )
    check "## * `ant <packages/util/ant/package.html>`_ - Ants." in text
    check text.find("`ant ") < text.find("`bee ") # (the front page is by name)
    check "staticRead(\"packages/bee/package.nim\")" in text
    check "More about bees." notin text

  test "a package in the registry: its summary and documentation from the text of its package.nim":
    let source = "## Bees.\n##\n## More \"\"\" about bees.\n\nimport x\n## not this\n"
    let p = registered("bee", Package(), pgkLibrary, "src/bee/", source)
    check p.name == "bee" and p.path == "src/bee/" and p.kind == pgkLibrary
    check p.summary == "Bees." and p.doc == "Bees.\n\nMore \"\"\" about bees."

  test "every package of the real registry has a summary and documentation":
    for p in generated.packages:
      check p.summary.len > 0 and p.summary.len <= 100
      check p.doc.startsWith(p.summary)

suite "extension points":
  const pointA = ExtensionPoint[int](name: "test/a")
  const pointB = ExtensionPoint[string](name: "test/b")
  const pointAString = ExtensionPoint[string](name: "test/a")

  proc ints(): seq[Contribution] {.nimcall, raises: [].} =
    @[contribute(pointA, 3), contribute(pointA, 1)]

  proc moreInts(): seq[Contribution] {.nimcall, raises: [].} =
    @[contribute(pointA, 2), contribute(pointB, "b")]

  proc strings(): seq[Contribution] {.nimcall, raises: [].} =
    @[contribute(pointAString, "oops")]

  func with(name: string, c: ContributeProc, depends: varargs[string]): Registered =
    Registered(name: name, package: Package(depends: @depends, contributes: c))

  func defining(): Registered =
    ## the package that defines the test points
    Registered(
      name: "test",
      package: Package(
        defines: @[
          PointDecl(name: "test/a", summary: "a number"),
          PointDecl(name: "test/b", summary: "a word"),
        ]
      ),
    )

  test "a point gives its values in dependency order, each package's in the order it gave them":
    let e =
      collectExtensions(@[defining(), with("one", ints), with("two", moreInts, "one")])
    check e.get(pointA) == @[3, 1, 2]
    check e.get(pointB) == @["b"]

  test "a point nobody contributed to is empty":
    check collectExtensions(@[defining(), pkg("x")]).get(pointA).len == 0

  test "two points of one name but different types are refused, naming the packages":
    expect PackageError:
      discard
        collectExtensions(@[defining(), with("one", ints), with("two", strings, "one")])

  test "each contribution says which package made it":
    let e =
      collectExtensions(@[defining(), with("one", ints), with("two", moreInts, "one")])
    check e.contributions("test/a").mapIt(it.source) == @["one", "one", "two"]
    check e.contributions("test/b").mapIt(it.source) == @["two"]
    check e.points == @["test/a", "test/b"]

  test "a contribution to a point nobody defines is refused, naming the package and the point":
    try:
      discard collectExtensions(@[with("one", ints)])
      check false
    except PackageError as e:
      check "'one'" in e.msg and "test/a" in e.msg and "no package defines" in e.msg

  test "the points a package defines are listed with it; the name must start with the package's":
    let ok = Registered(
      name: "x", package: Package(defines: @[PointDecl(name: "x/after", summary: "s")])
    )
    check collectPoints(@[ok]).mapIt(it.owner & ":" & it.point.name) == @["x:x/after"]
    expect PackageError:
      discard collectPoints(
        @[
          Registered(
            name: "x",
            package: Package(defines: @[PointDecl(name: "y/after", summary: "s")]),
          )
        ]
      )
    expect PackageError:
      discard collectPoints(
        @[
          ok,
          Registered(
            name: "x2",
            package: Package(defines: @[PointDecl(name: "x/after", summary: "s")]),
          ),
        ]
      )

  test "the real registry defines twenty-one points, and every contribution is to one of them":
    check generated.points.mapIt(it.point.name).sorted ==
      @[
        "activities/criteria", "calendar/days", "calendar/frames", "calendar/shades",
        "db/functions", "importer/after", "importer/steps", "map/frames",
        "names/landmarks", "names/rides", "plot/frames", "sectors/kinds",
        "subject/keys", "subject/subjects", "subject/values", "summary/insets",
        "summary/sections", "upkeep/tasks", "user/has", "user/made", "web/pages",
      ]
    for name in generated.extensions.points:
      check name in generated.points.mapIt(it.point.name)
      for c in generated.extensions.contributions(name):
        check c.source.len > 0
    check generated.extensions.contributions("importer/after").mapIt(it.source) ==
      @["tags", "activities", "climbs", "segments"]
        # (the missing sensors first, as tags is below; the climbs and segments selections after the activities')
    # the heights of the ground are kept, and stored before the ascent is worked out from them
    let tasks = generated.extensions.get(upkeepPoint).mapIt(it.name)
    check tasks.find("terrain") in 0 ..< tasks.find("ascent")

  test "the real registry gives the importer its steps: the readings and the tags":
    let steps = generated.extensions.get(importStepPoint)
    check steps.mapIt(it.labels).sorted == @["readings", "tags"]

suite "fragments":
  func withFragments(
      name: string, fragments: seq[Fragment], depends: varargs[string]
  ): Registered =
    Registered(name: name, package: Package(depends: @depends, fragments: fragments))

  test "the fragments come in the order of the packages, each package's in its own order":
    let fs = collectFragments(
      @[
        withFragments(
          "a",
          @[
            Fragment(name: "a/001-x.sql", sql: "create table ta (x)"),
            Fragment(name: "a/002-y.sql", sql: "create table tb (x)"),
          ],
        ),
        withFragments("b", @[Fragment(name: "b/001-z.sql", sql: "create table tc (x)")]),
      ]
    )
    check fs.mapIt(it.name) == @["a/001-x.sql", "a/002-y.sql", "b/001-z.sql"]

  test "a fragment in the wrong package is refused":
    expect PackageError:
      discard collectFragments(
        @[
          withFragments(
            "a", @[Fragment(name: "b/001-x.sql", sql: "create table ta (x)")]
          )
        ]
      )

  test "a table that refers to a table of a package it does not depend on is refused":
    let a = withFragments(
      "a",
      @[Fragment(name: "a/001-x.sql", sql: "create table ta (id integer primary key)")],
    )
    let b = Fragment(
      name: "b/001-x.sql", sql: "create table tb (a integer references ta(id))"
    )
    check collectFragments(@[a, withFragments("b", @[b], "a")]).len == 2
    expect PackageError:
      discard collectFragments(@[a, withFragments("b", @[b])])

  test "a view of another package's table is refused, even one it depends on":
    let a = withFragments(
      "a",
      @[Fragment(name: "a/001-x.sql", sql: "create table ta (id integer primary key)")],
    )
    let own = Fragment(name: "a/002-v.sql", sql: "create view va as select id from ta")
    check collectFragments(@[withFragments("a", a.package.fragments & own)]).len == 2
    let b = Fragment(name: "b/001-v.sql", sql: "create view vb as select id from ta")
    expect PackageError:
      discard collectFragments(@[a, withFragments("b", @[b], "a")])

suite "the commands: their names in messages":
  test "a package names only its own command in its messages (\"nch climbs\" in climbs), never another's":
    let commands = generated.commands.mapIt(it.name)
    var found: seq[string]
    for p in generated.packages:
      let own = p.package.commands.mapIt(it.name)
      if own.len == 0:
        continue # (a library: it names what it is given)
      for s in sources(p.path):
        for i, whole in s.text.splitLines.toSeq:
          let l = whole.split("##")[0]
          for c in commands:
            if ("\"nch " & c & "\"") in l and c notin own:
              found.add s.path & ":" & $(i + 1) & ": nch " & c
    check found.len == 0
    if found.len > 0:
      echo "another package's command named: ", found.join(", ")

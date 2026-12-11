## A made-up world of packages, for the tests of what `nch packages` knows (`core/inventory`) and shows (`introspect`):
## db <- a <- b <- c; b defines a point that c contributes to twice, here.

import std/strutils
import nimchoo/core/[errors, extension, fragment, inventory, manifest, registry]

const pointP* = ExtensionPoint[int](name: "b/p", module: "b/points.nim")

type Named* = object
  name*: string

const pointN* = ExtensionPoint[Named](name: "b/n", module: "b/points.nim")
const pointF* =
  ExtensionPoint[proc(): int {.nimcall.}](name: "b/f", module: "b/points.nim")

proc seven*(): int =
  7

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(pointP, 7), contribute(pointP, 8)]

const contributedAt* =
  staticRead(currentSourcePath()).splitLines.find(
    "  @[contribute(pointP, 7), contribute(pointP, 8)]"
  ) + 1 ## the line of the calls above, found (formatting moves it)

func frag(name, sql: string): Fragment =
  Fragment(name: name, sql: sql)

proc world*(): Inventory {.raises: [].} =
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

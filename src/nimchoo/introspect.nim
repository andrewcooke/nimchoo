## `nch packages`: the program describing itself: its packages, their dependencies, tables, commands and extension points.
## It is built into `nch` and not a package, because it needs the whole registry (which a package cannot import).  What
## the views are made of is `core/inventory.nim`; here are the command line and the printing.

import std/[algorithm, editdistance, options, sequtils, strformat, strutils]
import ./core/[errors, globals, inventory, manifest]
import ./packages/ui/[live, style, vocabulary]
import ./packages/util/args/[args, usage]
import ./registry as generated

{.push raises: [].}

const headOptions = hoNone ## `nch packages` reads the registry, not a database

type
  View* = enum
    vList
    vDetail
    vPoints
    vTree

  Params* = object ## what `nch packages` is asked to show
    case view*: View
    of vDetail:
      package*: string
    of vTree:
      root*: string
      reverse*: bool ## what depends on `root`, not what it depends on
    of vList:
      filter*: PackageFilter ## `-U`, `-B`, `-T`: which packages
    of vPoints:
      discard

  Raw = object ## what the options fill in
    help, reverse: bool
    name: string
    filter: PackageFilter

proc inventory(): Inventory =
  try:
    inventoryOf(
      generated.packages, generated.extensions, generated.points, generated.schema
    )
  except PackageError as e:
    raiseAssert e.msg # (the registry has already been checked when it was compiled)

proc completePackages(g: Globals, typed: string): seq[string] {.nimcall, raises: [].} =
  ## The names of the packages that start with what is typed.
  for p in inventory().packages:
    if p.name.startsWith(typed):
      result.add p.name

proc completeTables(g: Globals, typed: string): seq[string] {.nimcall, raises: [].} =
  ## The names of the tables that start with what is typed.
  for t in inventory().tables:
    if t.name.startsWith(typed):
      result.add t.name

func packagesSpec*(): Spec[Raw] =
  ## The options of `nch packages`, each with its help, and its modes (one for each `View`).
  Spec[Raw](
    modes: @[
      vList: mode("[-U NAME] [-B NAME] [-T TABLE]", ~"the packages"),
      vDetail: mode("PACKAGE", ~"one package, all about it"),
      vPoints: mode("--points", ~"the extension points"),
      vTree: mode(
        "PACKAGE --graph [--reverse]",
        ~"the tree of what it uses (with `--reverse`, of what uses it)",
      ),
    ],
    opts: @[
      custom(
        Raw,
        ["-U"],
        true,
        "NAME",
        ~"only the packages that use package NAME (one of those counted by U in their U/B)",
        completion = completesFrom(completePackages),
        body = (p.filter.uses = some(value); fine),
      ),
      custom(
        Raw,
        ["-B"],
        true,
        "NAME",
        ~"only the packages that package NAME uses (one of those counted by B in their U/B)",
        completion = completesFrom(completePackages),
        body = (p.filter.usedBy = some(value); fine),
      ),
      custom(
        Raw,
        ["-T"],
        true,
        "TABLE",
        ~"only the packages that own TABLE or may read it (`-U`, `-B` and `-T` go together, each narrowing the list further)",
        completion = completesFrom(completeTables),
        body = (p.filter.table = some(value); fine),
      ),
      custom(
        Raw,
        ["--points"],
        false,
        "",
        ~"the extension points: who defines each, and who contributes to it, in the order the contributions are used",
        body = fine, # (the mode says it)
      ),
      custom(
        Raw,
        ["--graph"],
        false,
        "",
        ~"the tree of what package NAME depends on, breadth first: what it uses itself, then what those add, and so on",
        body = fine, # (the mode says it)
      ),
      flag(
        Raw,
        ["--reverse"],
        reverse,
        ~"(with `--graph NAME`) the tree of what depends on NAME instead",
      ),
      helpFlag(Raw),
    ],
    positionalDoc:
      PositionalDoc(name: "PACKAGE", completion: completesFrom(completePackages)),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      p.name = arg
      fine,
  )

func finish(mode: View, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found (the modes say what goes together).
  case mode
  of vList:
    parsedOk(Params(view: vList, filter: raw.filter))
  of vDetail:
    parsedOk(Params(view: vDetail, package: raw.name))
  of vPoints:
    parsedOk(Params(view: vPoints))
  of vTree:
    parsedOk(Params(view: vTree, root: raw.name, reverse: raw.reverse))

func closeNames*(asked: string, names: seq[string]): seq[string] =
  ## The names that `asked` may be a misspelling of: those within two edits of it (ignoring case), or that hold it, the
  ## closest first.
  let a = asked.toLowerAscii
  var scored: seq[(int, string)]
  for n in names:
    let d = editDistanceAscii(a, n.toLowerAscii)
    if d <= 2 or (a.len >= 3 and a in n.toLowerAscii):
      scored.add (d, n)
  scored.sort()
  scored.mapIt(it[1])

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes.
  parseModes(args, packagesSpec(), Raw(), finish)

const intro = @[
  ~"The program describing itself: its packages, the ones that use the fewest others first, each with how many packages it uses and is used by (U/B) and what it is for; `-U`, `-B` and `-T` keep those that use a package, are used by one, or touch a table.  With the name of a package, its documentation and everything else about it: its layer, its tables, the commands it provides, the extension points it defines and those it contributes to."
]

proc usageText*(room: Room): seq[Line] =
  usageOf("packages", headOptions, packagesSpec().argsDoc, room, intro)

# --- the command -------------------------------------------------------------------------------------------------------

func unknown(what, asked: string, names: seq[string]): Line =
  ## "no package is called 'clmbs': did you mean climbs?", or with the names there are if none is close.
  let close = closeNames(asked, names)
  if close.len > 0:
    let maybe = close.join(" or ")
    ~"no {what} is called '{asked}': did you mean {maybe}?"
  else:
    let all = names.sorted.join(" ")
    ~"no {what} is called '{asked}' (they are: {all})"

proc packagesMain(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch packages ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch packages", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch packages", parsed.fix, packagesMain)
  of pkOk:
    discard
  let p = parsed.params
  let inv = inventory()
  let room = g.room(osOut)
  let asked =
    case p.view
    of vDetail: p.package
    of vTree: p.root
    else: ""
  let packageNames = inv.packages.mapIt(it.name)
  if p.view in {vDetail, vTree} and inv.lookup(asked).isNone:
    return failure(g, "nch packages", unknown("package", asked, packageNames))
  case p.view
  of vList:
    let f = p.filter
    for (option, name) in [("-U", f.uses), ("-B", f.usedBy)]:
      if name.isSome and inv.lookup(name.get).isNone:
        return failure(
          g,
          "nch packages",
          ~"`{option}`: " & unknown("package", name.get, packageNames),
        )
    if f.table.isSome and inv.tables.allIt(it.name != f.table.get):
      return failure(
        g,
        "nch packages",
        ~"`-T`: " & unknown("table", f.table.get, inv.tables.mapIt(it.name)),
      )
    let kept = inv.packages.countIt(inv.keeps(f, it))
    if kept > 0:
      g.showAll(osOut, summaryLines(inv, room, f))
    g.done(listDone(kept, some(inv.packages.len), "package", "packages"))
  of vDetail:
    g.showAll(osOut, detailLines(inv, p.package, room))
  of vPoints:
    g.showAll(osOut, pointLines(inv, room))
  of vTree:
    for (prefix, name) in treeLines(inv, p.root, p.reverse):
      g.show(osOut, ~"{prefix}<code {name}>")
  exitOk

proc packagesArgs(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch packages`, described (for tab completion).
  packagesSpec().argsDoc

const packagesCommand* = CommandDecl(
  name: "packages",
  summary: "the packages: what each is for, their dependencies and extension points",
  run: packagesMain,
  args: packagesArgs,
  head: headOptions,
)

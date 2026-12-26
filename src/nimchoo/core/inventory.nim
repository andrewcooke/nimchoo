## What the packages are, as a program can tell about itself: who depends on whom, which tables each owns and may read,
## which commands it provides, which extension points it defines and what each contributes.  Made from the registry
## (`inventoryOf`), and asked (which packages a filter keeps, the tree of what one uses) for `nch packages`, which draws
## it (`introspect.nim`).  Pure: no database, no terminal, so it is tested with made-up packages.

import std/[algorithm, options, sets, tables]
import ./[access, errors, extension, fragment, manifest, names, ownership]

{.push raises: [].}

type
  Contributed* = object
    ## one contribution: who made it, to which point, what it is and where it is made
    package*, point*: string
    name*: Option[string] ## what is contributed, when it says (`Contribution.name`)
    module*: string ## the file of the call to `contribute`, from the packages' directory
    line*: int

  PackageInfo* = object
    name*: string
    kind*: PgKind ## its pgkind: the directory it is in
    summary*, doc*: string
      ## what the package is for: its `##` documentation, and the first line of it
    path*: string
      ## its directory, from the top of the project ("src/nimchoo/pkg/format/fit/")
    layer*: int
      ## 0 for a package that depends on nothing, else one more than the highest of those it depends on
    depends*, dependents*: seq[string]
    tables*: seq[string] ## the tables it owns
    fragments*: seq[string]
    commands*: seq[tuple[name, summary: string]]
    defines*: seq[PointDecl]
    contributes*: seq[Contributed]

  PointInfo* = object
    kind*: PtKind
    name*, owner*, module*, summary*, typeName*: string
    contributors*: seq[Contributed] ## in the order they are used

  TableInfo* = object
    name*, owner*: string
    readers*: seq[string]
      ## the packages that may read it besides its owner; empty with `everyone`
    everyone*: bool ## every package may read it (the tables of `db`)

  Inventory* = object
    packages*: seq[PackageInfo] ## in dependency order
    points*: seq[PointInfo]
    tables*: seq[TableInfo]

func lookup*(inv: Inventory, name: string): Option[PackageInfo] =
  ## The package called `name` (as Nim compares names), if there is one.
  for p in inv.packages:
    if sameName(p.name, name):
      return some(p)

func contributed(c: Contribution): Contributed =
  Contributed(
    package: c.source, point: c.point, name: c.name, module: c.module, line: c.line
  )

func inventoryOf*(
    packages: seq[Registered],
    extensions: Extensions,
    points: seq[tuple[owner: string, point: PointDecl]],
    fragments: seq[Fragment],
): Inventory {.raises: [PackageError].} =
  ## The inventory of packages given in dependency order.  `fragments` are all of them, the database's own first.
  var layer: Table[string, int]
  var dependents: Table[string, seq[string]]
  for p in packages:
    var l = 0
    for d in p.package.depends:
      l = max(l, layer.getOrDefault(d.normalised) + 1)
      dependents.mgetOrPut(d.normalised, @[]).add p.name
    layer[p.name.normalised] = l
  let owners = tableOwners(fragments)
  var declared: Table[string, seq[string]]
  for p in packages:
    declared[p.name] = p.package.depends
  let access = newAccess(amEnforce, owners, declared)
  for p in packages:
    var info = PackageInfo(
      name: p.name,
      kind: p.kind,
      summary: p.summary,
      doc: p.doc,
      path: p.path,
      layer: layer.getOrDefault(p.name.normalised),
      depends: p.package.depends.sortedByIt(it.normalised),
      dependents: dependents.getOrDefault(p.name.normalised).sortedByIt(it.normalised),
      defines: p.package.defines,
    )
    for t, o in owners:
      if sameName(o, p.name):
        info.tables.add t
    info.tables.sort
    for f in fragments:
      if sameName(f.ownerName, p.name):
        info.fragments.add f.name
    for c in p.package.commands:
      info.commands.add (c.name, c.summary)
    for point in extensions.points:
      for c in extensions.contributions(point):
        if sameName(c.source, p.name):
          info.contributes.add c.contributed
    result.packages.add info
  for (owner, d) in points:
    var info = PointInfo(
      kind: d.kind, name: d.name, owner: owner, module: d.module, summary: d.summary
    )
    for c in extensions.contributions(d.name):
      info.typeName = c.typeName
      info.contributors.add c.contributed
    result.points.add info
  result.points.sort(
    proc(a, b: PointInfo): int =
      cmp(a.name, b.name)
  )
  for t, o in owners:
    var info = TableInfo(name: t, owner: o, everyone: o == sharedOwner)
    if not info.everyone:
      # (who may read it is the access model's to say: the one rule, which `nch db` shows too)
      let readers = access.readersOf(t)
      for p in packages:
        if p.name.normalised in readers:
          info.readers.add p.name
      info.readers.sort
    result.tables.add info
  result.tables.sort(
    proc(a, b: TableInfo): int =
      cmp(a.name, b.name)
  )

# --- what is asked ---------------------------------------------------------------------------------------------------

type PackageFilter* = object
  ## What narrows the list of packages (`nch packages --kind PGKIND -U NAME -B NAME --table TABLE`): each given is one
  ## more test.
  kind*: Option[PgKind] ## of this pgkind
  uses*: Option[string] ## that use this package (it is in their `depends`)
  usedBy*: Option[string] ## that this package uses (they are in its `depends`)
  table*: Option[string] ## that own this table or may read it

func keeps*(inv: Inventory, f: PackageFilter, p: PackageInfo): bool =
  ## Whether the package passes every test of the filter.  The names are those of a package and a table (checked
  ## before).
  if f.kind.isSome and p.kind != f.kind.get:
    return false
  if f.uses.isSome and not p.depends.hasName(f.uses.get):
    return false
  if f.usedBy.isSome:
    let user = inv.lookup(f.usedBy.get)
    if user.isNone or not user.get.depends.hasName(p.name):
      return false
  if f.table.isSome:
    var ok = false
    for t in inv.tables:
      if t.name == f.table.get:
        ok = sameName(t.owner, p.name) or t.everyone or t.readers.hasName(p.name)
    if not ok:
      return false
  true

func lookupPoint*(inv: Inventory, name: string): Option[PointInfo] =
  ## The extension point called `name`, if there is one.
  for pt in inv.points:
    if pt.name == name:
      return some(pt)

func neighbours(inv: Inventory, name: string, reverse: bool): seq[string] =
  let p = inv.lookup(name)
  if p.isNone:
    return
  if reverse: p.get.dependents else: p.get.depends

type TreeLine* = tuple[prefix, name: string]
  ## A line of a tree: the lines that draw it ("│   └── "), and the name of the package

func treeLines*(inv: Inventory, root: string, reverse = false): seq[TreeLine] =
  ## The tree of what `root` depends on (or, with `reverse`, of what depends on it), as far as it goes, breadth first:
  ## each package is drawn once, at the shallowest place it is needed (the first a breadth-first walk from `root` meets
  ## it), so what `root` uses itself is all directly under it, what those use that is not already there under them, and
  ## so on.
  let found = inv.lookup(root)
  doAssert found.isSome
  let start = found.get.name
  var home: Table[string, string] # package -> the package it is drawn under
  var met = toHashSet([start.normalised])
  var queue = @[start]
  var at = 0
  while at < queue.len:
    let u = queue[at]
    inc at
    for k in neighbours(inv, u, reverse):
      if k.normalised notin met:
        met.incl k.normalised
        home[k.normalised] = u.normalised
        queue.add k

  type Node = tuple[depth: int, name: string]
  var nodes: seq[Node]
  func draw(
      inv: Inventory,
      name: string,
      depth: int,
      home: Table[string, string],
      nodes: var seq[Node],
      reverse: bool,
  ) =
    nodes.add (depth, name)
    for k in neighbours(inv, name, reverse):
      if home.getOrDefault(k.normalised) == name.normalised:
        draw(inv, k, depth + 1, home, nodes, reverse)

  draw(inv, start, 0, home, nodes, reverse)
  # the connectors: a package is the last under its parent if no later one has its depth before one that is less deep
  func later(nodes: seq[Node], i, depth: int): bool =
    for j in i + 1 .. nodes.high:
      if nodes[j].depth < depth:
        return false
      if nodes[j].depth == depth:
        return true
    false

  var open: seq[bool]
    # for each depth: whether the package drawn there has a later sibling (a line goes on down)
  for i, n in nodes:
    if n.depth == 0:
      result.add ("", n.name)
      open = @[false]
      continue
    let more = later(nodes, i, n.depth)
    var prefix = ""
    for d in 1 ..< n.depth:
      prefix.add(if open[d]: "│   " else: "    ")
    open.setLen(n.depth + 1)
    open[n.depth] = more
    result.add (prefix & (if more: "├── " else: "└── "), n.name)

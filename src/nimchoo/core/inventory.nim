## What the packages are, as a program can tell about itself: who depends on whom, which tables each owns and may read,
## which commands it provides, which extension points it defines and what each contributes.  Made from the registry
## (`inventoryOf`), then drawn as a list, a tree or the extension points for `nch packages`.  Pure: no database, no
## terminal, so every view is tested with made-up packages.

import std/[algorithm, options, sequtils, sets, strformat, strutils, tables]
import
  ./[
    access, errors, extension, fragment, manifest, line, markup, names, ownership,
    ruled, wrap,
  ]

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

# --- the views ---------------------------------------------------------------------------------------------------------

func listOf(items: seq[string]): string =
  if items.len == 0:
    "-"
  else:
    items.join(", ")

type PackageFilter* = object
  ## What narrows the list of packages (`nch packages --kind PGKIND -U NAME -B NAME --table TABLE`): each given is one more test.
  kind*: Option[PgKind] ## of this pgkind
  uses*: Option[string] ## that use this package (it is in their `depends`)
  usedBy*: Option[string] ## that this package uses (they are in its `depends`)
  table*: Option[string] ## that own this table or may read it

func keeps*(inv: Inventory, f: PackageFilter, p: PackageInfo): bool =
  ## Whether the package passes every test of the filter.  The names are those of a package and a table (checked before).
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

func pkg(name: string): Line =
  ## The name of a package, in its style.
  ~"<code {name}>"

func pkgList(names: seq[string], between = ", "): Line =
  ## Names of packages, each in its style; "-" for none.
  if names.len == 0:
    return ~"-"
  for k, n in names:
    if k > 0:
      result.add span(between)
    result.add span(n, "code")

func counted(names: seq[string]): seq[string] =
  ## Each name once, in the order first given, with how many times it is there ("map/frames ×2"); each kept on one line
  ## when wrapped.  The one way a list of names is counted (`namedList` draws it).
  var seen: seq[string]
  var times: seq[int]
  for n in names:
    let at = seen.find(n)
    if at < 0:
      seen.add n
      times.add 1
    else:
      inc times[at]
  for k, n in seen:
    result.add unbroken(
      if times[k] > 1:
        fmt"{n} ×{times[k]}"
      else:
        n
    )

func namedList(items: seq[string], style: StyleName, between = ", "): Line =
  ## Items of `counted()` (or plain names), the name of each in `style` and what follows it ("×2") not.
  for k, it in items:
    if k > 0:
      result.add span(between)
    let name = it.split(noBreak)[0]
    result.add span(name, style)
    if name.len < it.len:
      result.add span(it[name.len .. ^1])

type DocState = object
  ## Where a line of documentation starts: inside `**` or backticks (a phrase can be wrapped over lines).
  strong, code: bool

func docLine(text: string, state: var DocState): Line =
  ## A line of documentation (RST): what is between backticks (`map`, `nch climbs`) as literal text (`code`, without the
  ## backticks: they are the mark only without colour), and what is between `**` in `em`, without them.  `state` says
  ## where the line starts, and is left saying where it ends.
  var plainText = ""
  template flush() =
    if plainText.len > 0:
      var styles: seq[string]
      if state.strong:
        styles.add "em"
      if state.code:
        styles.add "code"
      result.add Span(text: plainText, styles: styles.mapIt(anyStyle(it)))
      plainText = ""

  var i = 0
  while i < text.len:
    if not state.code and text.continuesWith("**", i):
      flush()
      state.strong = not state.strong
      i += 2
    elif text[i] == '`':
      flush()
      state.code = not state.code
      inc i
    else:
      plainText.add text[i]
      inc i
  flush()

func summaryLines*(inv: Inventory, room: Room, filter = PackageFilter()): seq[Line] =
  ## One line for each package, those that use fewest first and, of those, the most used first (the more fundamental
  ## first): its pgkind, how many packages it uses and is used by (`U/B`, explained under the table), and what it is for, then what it provides (commands, in `code`; the extension points it defines; those it contributes to).  Only those
  ## the filter keeps.  As styled lines.
  var order = inv.packages.filterIt(inv.keeps(filter, it))
  order.sort(
    proc(a, b: PackageInfo): int =
      result = cmp(a.depends.len, b.depends.len)
      if result == 0:
        result = cmp(b.dependents.len, a.dependents.len)
      if result == 0:
        result = cmp(a.name.normalised, b.name.normalised)
  )
  var rows: seq[seq[Line]]
  for p in order:
    # what it provides follows what it is for: "Defines users and the extension point user/has.  Contributes to web/pages.", the names of
    # commands in the style of commands
    var state: DocState
    var what: Line = docLine(p.summary, state)
    var defines: seq[Line]
    for c in p.commands:
      defines.add ~"<code nch {c.name}>" # (a command is never named alone)
    let points = p.defines.mapIt(it.name)
    if points.len > 0:
      let them = if points.len == 1: "the extension point" else: "the extension points"
      defines.add ~"{them} " & namedList(points, styleName"code")
    if defines.len > 0:
      what.add ~"  Defines "
      for k, d in defines:
        if k > 0:
          what.add span((if k == defines.high: " and " else: ", "))
        what.add d
      what.add span(".")
    if p.contributes.len > 0:
      let adds = counted(p.contributes.mapIt(it.point))
      what.add ~"  Contributes to "
      what.add namedList(adds, styleName"code")
      what.add span(".")
    rows.add @[
      pkg(p.name),
      plain(pgKinds[p.kind].name),
      ~"{p.depends.len}/{p.dependents.len}",
      what,
    ]
  result = ruled(@["package", "kind", "U/B", "meaning"], rows, room, right = {2})
  result.add ~"" # empty line
  for l in wrap("U/B: how many packages the package uses / is used by.", room.columns):
    result.add plain(l)

func pointNote(name, module, holds: string, kind = none(PtKind)): Line =
  ## What follows a point's name: its ptkind (if given), the module that declares it when the name does not say it
  ## (`activities/criteria` is in `activities/criterion.nim`), and the type it holds.
  var parts: seq[Line]
  if kind.isSome:
    parts.add ~"<em {ptKinds[kind.get].name}>"
  if module.split('/', 1)[^1] != name & ".nim":
    # (the module is said with its pgkind: "view/plot/frames.nim")
    parts.add ~"in <file {module}>"
  if holds.len > 0:
    parts.add ~"each a <code {holds}>"
  if parts.len == 0:
    return ~""
  result = ~" ("
  for k, p in parts:
    if k > 0:
      result.add span(", ")
    result.add p
  result.add span(")")

func whereMade(c: Contributed): Line =
  ## The file and line of the call to `contribute`: "activities/activityframes.nim:304".
  ~"<file {c.module}:{c.line}>"

func contributionLine(c: Contributed): Line =
  ## What a contribution is and where it is made: "`heartrate` (activities/activityframes.nim:304)".
  if c.name.isSome:
    ~"<code {c.name.get}> (" & whereMade(c) & ~")"
  else:
    ~"(" & whereMade(c) & ~")"

func lookupPoint*(inv: Inventory, name: string): Option[PointInfo] =
  ## The extension point called `name`, if there is one.
  for pt in inv.points:
    if pt.name == name:
      return some(pt)

func detailLines*(inv: Inventory, name: string, room: Room): seq[Line] =
  ## Everything about one package, as styled lines: the title, the documentation, and the fields in two columns (what each
  ## is, wrapped narrow, and what it holds).  `name` must be that of a package.
  let found = inv.lookup(name)
  doAssert found.isSome
  let p = found.get
  var fields: seq[seq[Line]] # (label, value: a table without headings)
  func field(label: string, value: Line): seq[Line] =
    @[plain(label), value]
  result.add ~"<em package ><code {p.name}>  <hide layer {p.layer}>"
  if p.doc.len > 0:
    result.add ~""
    var state: DocState
    for l in rst(p.doc, room.columns).split('\n'):
      result.add docLine(l, state)
    result.add ~""
  fields.add field("kind", ~"<em {pgKinds[p.kind].name}>: {pgKinds[p.kind].what}")
  fields.add field("source", ~"<file {p.path}>")
  fields.add field("depends on", pkgList(p.depends))
  fields.add field("used by", pkgList(p.dependents))
  fields.add field("fragments", plain(listOf(p.fragments)))
  fields.add field(
    "own tables",
    (if p.tables.len == 0: ~"-"
    else: namedList(p.tables, styleName"code")),
  )
  var owners: seq[string]
    # (the tables of others it may read, by their owner, in the order of the tables)
  var byOwner: seq[seq[string]]
  for t in inv.tables:
    if not sameName(t.owner, p.name) and (t.everyone or t.readers.hasName(p.name)):
      let k = owners.find(t.owner)
      if k < 0:
        owners.add t.owner
        byOwner.add @[t.name]
      else:
        byOwner[k].add t.name
  var reads: Line
  for k, o in owners:
    if k > 0:
      reads.add span("; ")
    reads.add span(o, "code")
    reads.add span(": ")
    reads.add namedList(byOwner[k], styleName"code")
  fields.add field("access to external tables", (if reads.len == 0: ~"-"
    else: reads))
  if p.commands.len == 0:
    fields.add field("commands", ~"-")
  for c in p.commands:
    fields.add field("command", ~"<code nch {c.name}> - {c.summary}")
  if p.defines.len == 0:
    fields.add field("defines extension points", ~"-")
  for d in p.defines:
    var holds = ""
    var added: seq[string]
      # (who contributes to it, in the order the contributions are used)
    for pt in inv.points:
      if pt.name == d.name:
        holds = pt.typeName
        for c in pt.contributors:
          added.add c.package
    let by = namedList(counted(added), styleName"code")
    var state: DocState
    fields.add field(
      "defines extension points",
      ~"<code {unbroken(d.name)}>" & pointNote(d.name, d.module, holds, some(d.kind)) &
        ~" - " & docLine(d.summary, state) & ~"; contributed to by " &
        (if by.len == 0: ~"nothing" else: by),
    )
  if p.contributes.len == 0:
    fields.add field("contributes to", ~"-")
  for k, c in p.contributes:
    let label = (if k == 0: "contributes to" else: "")
    fields.add field(label, ~"<code {c.point}>: " & contributionLine(c))
  result.add ruled(@["", ""], fields, room, narrow = 20)

func pointLines*(inv: Inventory, room: Room): seq[Line] =
  ## The extension points in a table for each ptkind, under its name and what it is, the reach-ups last; each point a row:
  ## who defines it (and the module, if its name does not say it), who contributes to it (in the order the contributions
  ## are used; a package that adds more than one is named once, "c ×2"), and what it is.  The type it holds is in the
  ## detail of the package that defines it (`detailLines()`), and each contribution in that of the point
  ## (`pointDetailLines()`).
  for kind in PtKind:
    var rows: seq[seq[Line]]
    for pt in inv.points:
      if pt.kind != kind:
        continue
      let added = namedList(counted(pt.contributors.mapIt(it.package)), styleName"code")
      var state: DocState
      rows.add @[
        ~"<code {pt.name}>" & pointNote(pt.name, pt.module, ""),
        pkg(pt.owner),
        (if added.len == 0: ~"-" else: added),
        docLine(pt.summary, state),
      ]
    if rows.len == 0:
      continue
    result.add ~"" # (above each table, the first too: apart from the command line)
    let (title, what) = ptKinds[kind]
    result.add ~"<em {title}>: {what}"
    result.add ~""
    result.add ruled(
      @["extension point", "defined by", "contributed to by (in order)", "what it is"],
      rows,
      room,
    )

func pointDetailLines*(inv: Inventory, name: string, room: Room): seq[Line] =
  ## One extension point: who defines it, where, what it holds and what it is for, then each contribution in the order
  ## they are used, with what it is and where it is made.  `name` must be that of a point.
  let found = inv.lookupPoint(name)
  doAssert found.isSome
  let pt = found.get
  result.add ~"<em extension point ><code {pt.name}>"
  result.add ~""
  var state: DocState
  var fields = @[
    @[~"kind", ~"<em {ptKinds[pt.kind].name}>: {ptKinds[pt.kind].what}"],
    @[~"defined by", pkg(pt.owner) & ~" in <file {pt.module}>"],
    @[~"what it is", docLine(pt.summary, state)],
  ]
  if pt.typeName.len > 0:
    fields.add @[~"each a", ~"<code {pt.typeName}>"]
  result.add ruled(@["", ""], fields, room, narrow = 20)
  result.add ~""
  if pt.contributors.len == 0:
    result.add ~"nothing contributes to it"
    return
  var rows: seq[seq[Line]]
  for c in pt.contributors:
    rows.add @[
      pkg(c.package),
      (if c.name.isSome: ~"<code {c.name.get}>" else: ~"-"),
      whereMade(c),
    ]
  result.add ruled(
    @["contributed by (in order)", "what", "where it is made"], rows, room
  )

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

## `nch packages`: the program describing itself: its packages, their dependencies, tables, commands and extension points.
## It is built into `nch` and not a package, because it needs the whole registry (which a package cannot import).  What
## the views are made of is `core/inventory.nim`; here are the command line and the views, each laid out for the window
## (`ui/window`: a table's headings stay), and printed wrapped to the terminal when it fits.

import std/[algorithm, editdistance, options, sequtils, strformat, strutils]
import ./registry as generated
import ./core/[errors, globals, inventory, line, manifest, markup, names, tabular, wrap]
import ./pkg/library/args/[args, usage]
import ./pkg/library/ui/[live, pager, style, vocabulary, window]

{.push raises: [].}

const headOptions = hoNone ## `nch packages` reads the registry, not a database

type
  View* = enum
    vList
    vDetail
    vPoints
    vPoint
    vTree

  Params* = object ## what `nch packages` is asked to show
    case view*: View
    of vDetail:
      package*: string
    of vTree:
      root*: string
      reverse*: bool ## what depends on `root`, not what it depends on
    of vList:
      filter*: PackageFilter ## `--kind`, `-U`, `-B`, `--table`: which packages
    of vPoints:
      discard
    of vPoint:
      point*: string

  Raw = object ## what the options fill in
    help, reverse: bool
    name, point: string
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

proc completePoints(g: Globals, typed: string): seq[string] {.nimcall, raises: [].} =
  ## The names of the extension points that start with what is typed.
  for pt in inventory().points:
    if pt.name.startsWith(typed):
      result.add pt.name

proc completeTables(g: Globals, typed: string): seq[string] {.nimcall, raises: [].} =
  ## The names of the tables that start with what is typed.
  for t in inventory().tables:
    if t.name.startsWith(typed):
      result.add t.name

func takeKind(p: var Raw, value: string): Problem =
  ## `--kind PGKIND`: a pgkind, by its name.
  let kind = pgKindNamed(value)
  if kind.isNone:
    let names = PgKind.toSeq.mapIt(pgKinds[it].name)
    return refuse(~"no pgkind is called '{value}' (they are: " & codeList(names) & ~")")
  p.filter.kind = kind
  fine

func kindHelp(): Line =
  ## The help of `--kind`: each pgkind, the lowest first, with what it is (`core/kinds`).
  result = ~"only the packages of this pgkind, the kind of package they are (the directory they are in), one of:"
  for k in PgKind:
    result.add span("\n")
    result.add codeList([pgKinds[k].name])
    result.add span(": " & pgKinds[k].what)

func packagesSpec*(): Spec[Raw] =
  ## The options of `nch packages`, each with its help, and its modes (one for each `View`).
  Spec[Raw](
    modes: @[
      vList:
        mode("[--kind PGKIND] [-U NAME] [-B NAME] [--table TABLE]", ~"the packages"),
      vDetail: mode("PACKAGE", ~"one package, all about it"),
      vPoints: mode("--points", ~"the extension points"),
      vPoint: mode(
        "--point POINT", ~"one extension point: each contribution, and where it is made"
      ),
      vTree: mode(
        "PACKAGE --graph [--reverse]",
        ~"the tree of what it uses (with `--reverse`, of what uses it)",
      ),
    ],
    opts: @[
      custom(
        Raw,
        ["--kind"],
        "PGKIND",
        kindHelp(),
        completion =
          Completion(kind: ckWords, words: PgKind.toSeq.mapIt(pgKinds[it].name)),
        body = takeKind(p, value),
      ),
      custom(
        Raw,
        ["-U"],
        "NAME",
        ~"only the packages that use package NAME (one of those counted by U in their U/B)",
        completion = completesFrom(completePackages),
        body = (p.filter.uses = some(value); fine),
      ),
      custom(
        Raw,
        ["-B"],
        "NAME",
        ~"only the packages that package NAME uses (one of those counted by B in their U/B)",
        completion = completesFrom(completePackages),
        body = (p.filter.usedBy = some(value); fine),
      ),
      custom(
        Raw,
        ["--table"],
        "TABLE",
        ~"only the packages that own TABLE or may read it (`--kind`, `-U`, `-B` and `--table` go together, each narrowing the list further)",
        completion = completesFrom(completeTables),
        body = (p.filter.table = some(value); fine),
      ),
      customFlag(
        Raw,
        ["--points"],
        ~"the extension points, in a table for each kind (presentation, pipeline, variant, reach-up: each said above its table): who defines each, and who contributes to it, in the order the contributions are used",
        body = fine, # (the mode says it)
      ),
      custom(
        Raw,
        ["--point"],
        "POINT",
        ~"one extension point (`plot/frames`): who defines it and what it is for, then each contribution in the order they are used, with what it is and the file and line where it is made",
        completion = completesFrom(completePoints),
        body = (p.point = value; fine),
      ),
      customFlag(
        Raw,
        ["--graph"],
        ~"the tree of what PACKAGE depends on, breadth first: what it uses itself, then what those add, and so on",
        body = fine, # (the mode says it)
      ),
      flag(Raw, ["--reverse"], reverse, ~"the tree of what depends on PACKAGE instead"),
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
  of vPoint:
    parsedOk(Params(view: vPoint, point: raw.point))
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
  ~"The program describing itself: the kinds of package, then its packages, the ones that use the fewest others first, each with its kind (its pgkind: the directory it is in), how many packages it uses and is used by (U/B) and what it is for; `--kind`, `-U`, `-B` and `--table` keep those of a pgkind, that use a package, are used by one, or touch a table.  With the name of a package, its documentation and everything else about it: its layer, its tables, the commands it provides, the extension points it defines and those it contributes to, each with the file and line where it is made.  With `--point`, one extension point and everything contributed to it."
]

proc usageText*(room: Room): seq[Line] =
  usageOf("packages", headOptions, packagesSpec().argsDoc, room, intro)

# --- the views ---------------------------------------------------------------------------------------------------------

func tabled(lines: seq[Line], room: Room, headed: bool): Laid =
  ## A table of the views, laid out for the window (`tableOf`) at the width it was wrapped to: not widened, so that a small
  ## table is not pulled across a wide terminal, nor printed differently from how it is drawn.
  tableOf(lines, room, headed, spread = some(0))

func listOf(items: seq[string]): string =
  if items.len == 0:
    "-"
  else:
    items.join(", ")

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
    result.add ~"<code {n}>"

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

func kindsOf(packages: seq[PackageInfo], room: Room): Laid =
  ## The pgkinds of the packages, lowest first: how many of them are of each, what it is, and what a package of it may
  ## use, where that is narrowed (`kinds.pgUses`), with `user` beside it above the libraries (`kinds.contextPackage`).
  var rows: seq[Line]
  for kind in PgKind:
    let n = packages.countIt(it.kind == kind)
    if n == 0:
      continue
    let (name, what) = pgKinds[kind]
    let rule = pgUses[kind].rule
    rows.add rowLine(
      @[
        plain(name),
        plain($n),
        if rule.len == 0:
          ~"{what}"
        elif kind == pgkLibrary:
          ~"{what}; {rule}"
        else:
          ~"{what}; {rule} (and `{contextPackage}`, who a command is for)",
      ]
    )
  tabled(
    ruled(@[headingsLine(@["kind", "packages", "what it is"])] & rows, room),
    room,
    headed = true,
  )

func summaryOf*(inv: Inventory, room: Room, filter = PackageFilter()): Laid =
  ## One line for each package, those that use fewest first and, of those, the most used first (the more fundamental
  ## first): its pgkind, how many packages it uses and is used by (`U/B`, explained under the table), and what it is for, then what it provides (commands, in `code`; the extension points it defines; those it contributes to).  Only those
  ## the filter keeps.  Above it, the pgkinds of those packages (`kindsOf`).  Laid out for the window, the tables'
  ## headings staying.
  var order = inv.packages.filterIt(inv.keeps(filter, it))
  order.sort(
    proc(a, b: PackageInfo): int =
      result = cmp(a.depends.len, b.depends.len)
      if result == 0:
        result = cmp(b.dependents.len, a.dependents.len)
      if result == 0:
        result = cmp(a.name.normalised, b.name.normalised)
  )
  var rows: seq[Line]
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
    rows.add rowLine(
      @[
        pkg(p.name),
        plain(pgKinds[p.kind].name),
        ~"{p.depends.len}/{p.dependents.len}",
        what,
      ]
    )
  var after = @[~""]
  for l in wrap("U/B: how many packages the package uses / is used by.", room.columns):
    after.add plain(l)
  kindsOf(order, room) & textOf(@[~""], room) &
    tabled(
      ruled(@[headingsLine(@["package", "kind", "U/B", "meaning"])] & rows, room),
      room,
      headed = true,
    ) & textOf(after, room)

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

func detailOf*(inv: Inventory, name: string, room: Room): Laid =
  ## Everything about one package, laid out for the window: the title, the documentation, and the fields in two columns (what each
  ## is, wrapped narrow, and what it holds).  `name` must be that of a package.
  let found = inv.lookup(name)
  doAssert found.isSome
  let p = found.get
  var fields: seq[Line] # (label, value: a table without headings)
  func field(label: string, value: Line): Line =
    rowLine(@[plain(label), value])
  var text = @[~"<em package ><code {p.name}>  <hide layer {p.layer}>"]
  if p.doc.len > 0:
    text.add ~""
    var state: DocState
    for l in rst(p.doc, room.columns).split('\n'):
      text.add docLine(l, state)
    text.add ~""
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
    reads.add ~"<code {o}>"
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
  textOf(text, room) & tabled(ruled(fields, room, narrow = 20), room, headed = false)

func pointsOf*(inv: Inventory, room: Room): Laid =
  ## The extension points in a table for each ptkind (each laid out for the window, its headings staying), under its name and what it is, the reach-ups last; each point a row:
  ## who defines it (and the module, if its name does not say it), who contributes to it (in the order the contributions
  ## are used; a package that adds more than one is named once, "c ×2"), and what it is.  The type it holds is in the
  ## detail of the package that defines it (`detailOf()`), and each contribution in that of the point (`pointDetailOf()`).
  result = textOf(@[], room)
  for kind in PtKind:
    var rows: seq[Line]
    for pt in inv.points:
      if pt.kind != kind:
        continue
      let added = namedList(counted(pt.contributors.mapIt(it.package)), styleName"code")
      var state: DocState
      rows.add rowLine(
        @[
          ~"<code {pt.name}>" & pointNote(pt.name, pt.module, ""),
          pkg(pt.owner),
          (if added.len == 0: ~"-" else: added),
          docLine(pt.summary, state),
        ]
      )
    if rows.len == 0:
      continue
    let (title, what) = ptKinds[kind]
    result =
      result & textOf(@[~"", ~"<em {title}>: {what}", ~""], room) &
      # (a blank line above each table, the first too: apart from the command line)
      tabled(
        ruled(
          @[
            headingsLine(
              @[
                "extension point", "defined by", "contributed to by (in order)",
                "what it is",
              ]
            )
          ] & rows,
          room,
        ),
        room,
        headed = true,
      )

func pointDetailOf*(inv: Inventory, name: string, room: Room): Laid =
  ## One extension point: who defines it, where, what it holds and what it is for, then each contribution in the order
  ## they are used, with what it is and where it is made; laid out for the window.  `name` must be that of a point.
  let found = inv.lookupPoint(name)
  doAssert found.isSome
  let pt = found.get
  let title = textOf(@[~"<em extension point ><code {pt.name}>", ~""], room)
  var state: DocState
  var fields = @[
    rowLine(@[~"kind", ~"<em {ptKinds[pt.kind].name}>: {ptKinds[pt.kind].what}"]),
    rowLine(@[~"defined by", pkg(pt.owner) & ~" in <file {pt.module}>"]),
    rowLine(@[~"what it is", docLine(pt.summary, state)]),
  ]
  if pt.typeName.len > 0:
    fields.add rowLine(@[~"each a", ~"<code {pt.typeName}>"])
  result =
    title & tabled(ruled(fields, room, narrow = 20), room, headed = false) &
    textOf(@[~""], room)
  if pt.contributors.len == 0:
    return result & textOf(@[~"nothing contributes to it"], room)
  var rows: seq[Line]
  for c in pt.contributors:
    rows.add rowLine(
      @[
        pkg(c.package),
        (if c.name.isSome: ~"<code {c.name.get}>" else: ~"-"),
        whereMade(c),
      ]
    )
  result =
    result &
    tabled(
      ruled(
        @[headingsLine(@["contributed by (in order)", "what", "where it is made"])] &
          rows,
        room,
      ),
      room,
      headed = true,
    )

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

proc shown(g: Globals, laid: LaidOut, last = none(Line)) =
  ## A view on stdout: wrapped to the terminal and printed if it fits, otherwise in the window (`showText`).
  g.showText(laid(g.room(osOut)).whole, laid, last)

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
        ~"`--table`: " & unknown("table", f.table.get, inv.tables.mapIt(it.name)),
      )
    let kept = inv.packages.countIt(inv.keeps(f, it))
    let last = doneLine(listDone(kept, some(inv.packages.len), "package", "packages"))
    if kept > 0:
      g.shown(
        proc(room: Room): Laid =
          summaryOf(inv, room, f),
        some(last),
      )
    else:
      g.show(osOut, last)
  of vDetail:
    g.shown(
      proc(room: Room): Laid =
        detailOf(inv, p.package, room)
    )
  of vPoints:
    g.shown(
      proc(room: Room): Laid =
        pointsOf(inv, room)
    )
  of vPoint:
    if inv.lookupPoint(p.point).isNone:
      return failure(
        g,
        "nch packages",
        unknown("extension point", p.point, inv.points.mapIt(it.name)),
      )
    g.shown(
      proc(room: Room): Laid =
        pointDetailOf(inv, p.point, room)
    )
  of vTree:
    let tree = treeLines(inv, p.root, p.reverse).mapIt(
        @[span(it.prefix, lineStyle)] & ~"<code {it.name}>"
      )
    g.shown(
      proc(room: Room): Laid =
        textOf(tree, room)
    )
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

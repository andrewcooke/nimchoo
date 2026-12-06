## The imports at the top of a module, in one order (CLAUDE.md, style): `std` first, as one bracketed list; then
## third-party libraries; then `core`; then the packages, by pgkind (the lowest first, `core/kinds.nim`) and name; then
## the rest of the project (the registry, the tools); then the module's own package (`./`); then the tests' support.
## One line for each directory, its names in a bracket and sorted; `from` lines after the plain import of their
## directory; `export` lines last.  `nimble fmt` runs this before nph, which then wraps what is long; a test checks every
## file (`tests/tools/test_importorder.nim`).
##
## nph does not do it, by design: it changes only the layout, never the code, and the order of imports is the order in
## which modules are initialised.  So a statement with a comment stays where it is, with those before it (an order
## arranged on purpose, said so: `tests/all.nim` imports `./support/env` first), and the rest are arranged after it.  Only
## the block at the top is arranged: the imports up to the first line that is not one (an import inside `when`, or
## further down, stays where it is).

import std/[algorithm, options, os, sequtils, strutils, tables]
import ../src/nimchoo/core/kinds

{.push raises: [].}

type
  Group = enum
    grStd
    grThirdParty
    grCore
    grPackage
    grProject
    grOwn
    grSupport

  Statement = object
    ## one statement of the block, its lines joined and its spaces made single
    text: string
    commented: bool ## it has a comment: it stays where it is, with those before it

  Block = object ## the imports at the top of a file
    first, last: int ## its lines (`last` is the last line of an import statement)
    statements: seq[Statement]

func isImportStart(line: string): bool =
  for word in ["import ", "from ", "export ", "import"]:
    if line.startsWith(word) and (word != "import" or line == "import"):
      return true

func single(text: string): string =
  ## The statement on one line, with single spaces, no space inside brackets and no trailing comma in a list.
  result = text.splitWhitespace.join(" ")
  result =
    result.replace("/ [", "/[").replace("[ ", "[").replace(" ]", "]").replace(",]", "]")

func findBlock(lines: seq[string]): Option[Block] =
  ## The block of imports at the top: from the first line that starts one to the last line of the statements that
  ## follow it, with blank lines between them; a statement goes on over its indented lines.
  var b = Block(first: -1)
  var i = 0
  while i < lines.len:
    let l = lines[i]
    if l.isImportStart:
      if b.first < 0:
        b.first = i
      var text = l
      var commented = "#" in l
      inc i
      while i < lines.len and lines[i].startsWith(" ") and lines[i].strip.len > 0:
        commented = commented or "#" in lines[i]
        text.add " " & lines[i]
        inc i
      b.statements.add Statement(text: single(text), commented: commented)
      b.last = i - 1
      continue
    if b.first >= 0 and l.strip.len > 0:
      break
    inc i
  if b.first < 0:
    none(Block)
  else:
    some(b)

func splitTop(text: string, by: char): seq[string] =
  ## `text` split at `by`, but not inside brackets.
  var depth = 0
  var part = ""
  for c in text:
    if c == '[':
      inc depth
    elif c == ']':
      dec depth
    if c == by and depth == 0:
      result.add part.strip
      part = ""
    else:
      part.add c
  if part.strip.len > 0:
    result.add part.strip

type Entry = object ## what a statement brings in, by the directory written
  dir: string
    ## as written: "std", "../../library/ui", "nimchoo/core", "" (a library's top module: "zippy")
  names: seq[string] ## "x", or "x as y"
  fromNames: seq[string]
    ## for `from dir/x import ...`: the names; `names` is then the module
  isFrom: bool

func entriesOf(s: Statement): seq[Entry] =
  ## The entries of an import or from statement (not of an export).
  if s.text.startsWith("from "):
    let rest = s.text["from ".len .. ^1]
    let at = rest.find(" import ")
    let path = rest[0 ..< at]
    let slash = path.rfind('/')
    return @[
      Entry(
        dir: (if slash < 0: "" else: path[0 ..< slash]),
        names: @[(if slash < 0: path else: path[slash + 1 .. ^1])],
        fromNames: rest[at + " import ".len .. ^1].splitTop(','),
        isFrom: true,
      )
    ]
  for item in s.text["import".len .. ^1].strip.splitTop(','):
    let open = item.find("/[")
    if open >= 0 and item.endsWith("]"):
      result.add Entry(dir: item[0 ..< open], names: item[open + 2 ..^ 2].splitTop(','))
    else:
      let path = item.split(" as ")[0]
      let slash = path.rfind('/')
      if slash < 0:
        result.add Entry(dir: "", names: @[item])
      else:
        result.add Entry(dir: item[0 ..< slash], names: @[item[slash + 1 .. ^1]])

proc place(
    dir, file, root: string
): tuple[group: Group, key: string, resolved: string] =
  ## Where a directory of imports goes, seen from `file` (from the top of the repository, `root`).
  let here = file.parentDir
  if dir == "std" or dir.startsWith("std/"):
    return (grStd, dir, dir)
  var resolved = ""
  if dir.startsWith("nimchoo/") or dir == "nimchoo":
    resolved = "src/" & dir
  elif dir.startsWith(".") or (dir.len > 0 and dirExists(root / here / dir)):
    resolved = normalizedPath(here / dir).replace('\\', '/')
  elif dir.len == 0:
    return (grThirdParty, "", "")
  else:
    return (grThirdParty, dir, dir)
  let own =
    if file.startsWith("src/nimchoo/pkg/"):
      file.split('/')[0 .. 4].join("/")
    elif file.startsWith("src/nimchoo/core/"):
      "src/nimchoo/core"
    else:
      here
  if resolved == own or resolved.startsWith(own & "/"):
    return (grOwn, resolved, resolved)
  if resolved == "src/nimchoo/core" or resolved.startsWith("src/nimchoo/core/"):
    return (grCore, resolved, resolved)
  if resolved.startsWith("src/nimchoo/pkg/"):
    let parts = resolved.split('/')
    let kind = (if parts.len > 3: pgKindNamed(parts[3]) else: none(PgKind))
    let rank = (if kind.isSome: $kind.get.ord else: "9")
    return (grPackage, rank & "/" & resolved["src/nimchoo/pkg/".len .. ^1], resolved)
  if resolved.startsWith("tests/"):
    return (grSupport, resolved, resolved)
  (grProject, resolved, resolved)

func nameKey(name: string): string =
  name.strip(chars = {'`'}).toLowerAscii.replace("_", "")

func written(dir, name: string): string =
  if dir.len == 0:
    name
  else:
    dir & "/" & name

proc arrangedStatements*(file, root: string, statements: seq[string]): seq[string] =
  ## The statements of a block of imports (each on one line), in the order of this module.  `file` is from the top of
  ## the repository (`root`), to resolve the relative paths.
  type Slot = object
    group: Group
    key, dir: string
    names: seq[string]
    froms: OrderedTable[string, seq[string]] # module -> names

  var slots: OrderedTable[string, Slot] # by group and resolved directory
  var exports: seq[string]
  for text in statements:
    if text.startsWith("export "):
      exports.add text
      continue
    for e in entriesOf(Statement(text: text)):
      let (group, key, resolved) = place(e.dir, file, root)
      let id =
        $group.ord & "|" & key & "|" & resolved & "|" &
        (if group == grThirdParty: e.dir else: "")
      if id notin slots:
        slots[id] = Slot(group: group, key: key, dir: e.dir)
      if e.isFrom:
        for n in e.names:
          for f in e.fromNames:
            try:
              if f notin slots[id].froms.mgetOrPut(n, @[]):
                slots[id].froms[n].add f
            except KeyError:
              raiseAssert "the slot was just made"
      else:
        for n in e.names:
          try:
            if n notin slots[id].names:
              slots[id].names.add n
          except KeyError:
            raiseAssert "the slot was just made"
  var ordered = slots.values.toSeq
  ordered.sort(
    proc(a, b: Slot): int =
      result = cmp(a.group.ord, b.group.ord)
      if result == 0:
        result = cmp(a.key, b.key)
      if result == 0:
        result = cmp(a.dir, b.dir)
  )
  for s in ordered:
    if s.dir.len == 0 and s.group == grThirdParty:
      # (top modules of libraries, `import zippy`: each on a line of its own, as there is no directory to bracket)
      for n in s.names.sortedByIt(it.nameKey):
        result.add "import " & n
    else:
      # (a module renamed with `as` on a line of its own: nph wraps a bracket that holds one badly)
      let plain = s.names.filterIt(" as " notin it).sortedByIt(it.nameKey)
      if plain.len == 1:
        result.add "import " & written(s.dir, plain[0])
      elif plain.len > 1:
        result.add "import " & s.dir & "/[" & plain.join(", ") & "]"
      for n in s.names.filterIt(" as " in it).sortedByIt(it.nameKey):
        result.add "import " & written(s.dir, n)
    var modules = s.froms.keys.toSeq
    modules.sort(
      proc(a, b: string): int =
        cmp(a.nameKey, b.nameKey)
    )
    for m in modules:
      try:
        result.add "from " & written(s.dir, m) & " import " &
          s.froms[m].sortedByIt(it.nameKey).join(", ")
      except KeyError:
        raiseAssert "a key of the table"
  result.add exports

func fixed(b: Block): int =
  ## How many statements stay where they are: up to the last with a comment.
  for i, s in b.statements:
    if s.commented:
      result = i + 1

proc wanted(file, root: string, b: Block): seq[string] =
  let kept = b.fixed
  b.statements[0 ..< kept].mapIt(it.text) &
    arrangedStatements(file, root, b.statements[kept .. ^1].mapIt(it.text))

proc inOrder*(file, root, text: string): bool =
  ## Whether the block of imports at the top of `text` is in this module's order (as nph lays it out: compared statement
  ## by statement, on one line each).
  let found = findBlock(text.splitLines)
  found.isNone or found.get.statements.mapIt(it.text) == wanted(file, root, found.get)

proc arranged*(file, root, text: string): string =
  ## `text` with its block of imports in order, a statement a line (for nph to wrap), those with a comment as they were;
  ## as it is if it is in order already.
  if inOrder(file, root, text):
    return text
  let lines = text.splitLines
  let b = findBlock(lines).get
  let kept = b.fixed
  # (the statements kept are kept as they were written, comments and all: the lines up to the end of the last of them)
  var keptEnd = b.first
  var seen = 0
  while seen < kept:
    if lines[keptEnd].isImportStart:
      inc seen
    inc keptEnd
  while keptEnd <= b.last and not lines[keptEnd].isImportStart and
      lines[keptEnd].strip.len > 0:
    inc keptEnd
  let rest = arrangedStatements(file, root, b.statements[kept .. ^1].mapIt(it.text))
  (lines[0 ..< keptEnd] & rest & lines[b.last + 1 .. ^1]).join("\n")

func arrangedHere*(path: string): bool =
  ## Whether the file (from the top of the repository) is one whose imports are arranged: not the generated registry
  ## (its imports are in dependency order, as the generator writes them), nor the tests' data (files as they are found).
  path != "src/nimchoo/registry.nim" and not path.startsWith("tests/data/")

when isMainModule:
  ## `importorder PATH...` puts the imports of each file in order, and of each `.nim` file under a directory; with
  ## `--check`, says which are not and exits 1.
  let root = currentSourcePath().parentDir.parentDir
  var check = false
  var files: seq[string]
  for a in commandLineParams():
    if a == "--check":
      check = true
    elif dirExists(a):
      for f in walkDirRec(a):
        if f.endsWith(".nim"):
          files.add f
    else:
      files.add a
  var wrong: seq[string]
  for f in files:
    let file = relativePath(absolutePath(f), root).replace('\\', '/')
    if not file.arrangedHere:
      continue
    try:
      let text = readFile(f)
      if not inOrder(file, root, text):
        wrong.add f
        if not check:
          writeFile(f, arranged(file, root, text))
    except IOError as e:
      quit "importorder: " & e.msg
  if check and wrong.len > 0:
    echo "the imports are not in order (run: nimble fmt): " & wrong.join(" ")
    quit 1

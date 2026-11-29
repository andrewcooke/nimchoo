## The exported symbols that nothing outside their module uses (a tool for keeping the code tidy: no part of nch).
##
##     nimble unused                       # build/unused, run on nimchoo
##     build/unused [--jobs N]             # N nimsuggest processes at once (default 4, each about 1 GB)
##
## The compiler warns of a symbol that is neither exported nor used, but never of an exported one: it checks one module
## at a time, and an exported symbol might be used by another.  This asks nimsuggest, which sees the whole program
## (`src/nch.nim`, every main file under `tests/` and the other tools, imported by one root under `build/unused-work/`), for
## the uses of each exported proc, func, iterator, converter, template, macro, const and type of `src/` (not fields,
## enum values, or the generated registry), and sorts them:
##
## * **unused**: used nowhere: delete it.
## * **local only**: used only in its own module: drop the `*`.  Marked when a use is inside a template or macro of the
##   module, where dropping it may break the callers: a macro that builds the call from a name needs it exported.
## * **tests only**: used by tests and nothing else, not even its own module: dead but for them.
##
## A symbol used by its own module and by tests (exported for them) is not reported.  A type is reported only when
## nothing uses it (a use of one of its enum values is a use of it): a type that is used but not named elsewhere may
## still have to be exported (its values are, an exported proc returns it).
## * **unchecked**: operators and the procs Nim calls by name (`hash`, `$`, `items` ...) that nimsuggest saw no use of:
##   the compiler calls them where nimsuggest does not look (a `Table` calls `hash`).  Listed, not counted.
##
## nimsuggest misses some uses (a name passed as an argument inside a generic body: `x in names` in a `proc f[T]`), so
## the source is read too: a symbol is reported only if its name, as Nim compares names, is also missing from the code
## (not the comments) of every file that would make the verdict milder.  A name that two symbols share can hide one that
## is unused; nothing is reported that is used.  A symbol with `{.used.}` is left out.
##
## nimsuggest answers each question about a quarter of a second after it is asked, idle (protocol `--v3` is fast but
## answers differently), so the questions are shared between processes, each with a cache of its own (processes that
## share one leave most questions unanswered).  Exit 0 when it has run (whatever it found: it is a
## report, not a check), 2 when it could not.

import
  std/
    [algorithm, options, os, osproc, sequtils, sets, strformat, strutils, sugar, tables]
import nimchoo/core/names

{.push raises: [].}

type
  Answer* = object ## a line of nimsuggest's answers
    kind*: string ## "def", "use", "outline"
    symKind*: string ## "skProc", "skConst" ...
    name*: string ## qualified: "steps.innerStep"
    file*: string ## absolute; "" when the use was made by code that has no place (`fmt`)
    line*, col*: int ## 1-based line, 0-based column

  Place* = enum ## where a symbol is used
    plOwn ## its own module
    plTests ## a test
    plElsewhere ## the program or a tool (or a place that cannot be told: `fmt`)

  Verdict* = enum
    vUnused = "unused"
    vTestsOnly = "tests only"
    vLocal = "local only"
    vUsed = "used"
      ## or nothing to say: used by its module and its tests (exported for them), or a type used at all

  Symbol* = object ## an exported symbol of the sources, and what was found of its uses
    symKind*, name*, qualified*, file*: string
    line*, col*: int
    verdict*: Verdict
    inTemplate*: bool
      ## a use in its own module is inside a template or macro (`vLocal` only)
    implicit*: bool ## an operator, or a proc that Nim calls by name
    answered*: bool ## nimsuggest answered for it (else it is judged by the code alone)

const
  kinds = [
    "skProc", "skFunc", "skIterator", "skConverter", "skTemplate", "skMacro", "skConst",
    "skType",
  ]
  calledByName =
    ["hash", "cmp", "items", "pairs", "mitems", "mpairs", "len", "high", "low"]
    ## procs that the compiler or the standard library calls for you
  generated = "registry.nim"
    ## made by `nimble registry`: its symbols are its generator's business

func parseAnswer*(row: string): Option[Answer] =
  ## A line of nimsuggest's answers (`def`, `use` or `outline`, tab-separated); none for anything else.
  let f = row.split('\t')
  if f.len < 7 or f[0] notin ["def", "use", "outline"]:
    return none(Answer)
  try:
    some(
      Answer(
        kind: f[0],
        symKind: f[1],
        name: f[2],
        file: f[4],
        line: parseInt(f[5]),
        col: parseInt(f[6]),
      )
    )
  except ValueError:
    none(Answer)

func bareName*(qualified: string): string =
  ## "steps.innerStep" -> "innerStep"; "ids.`$`" -> "$"
  let i = qualified.rfind('.')
  let n =
    if qualified.endsWith("`") and qualified.rfind(".`") >= 0:
      qualified[qualified.rfind(".`") + 1 .. ^1]
    elif i >= 0:
      qualified[i + 1 .. ^1]
    else:
      qualified
  n.strip(chars = {'`'})

func isIdentifier(s: string): bool =
  s.len > 0 and s[0] in IdentStartChars and s.allIt(it in IdentChars)

func isImplicit*(name: string): bool =
  ## An operator, or a proc the compiler calls by name: nimsuggest does not see those calls.
  not name.isIdentifier or name.normalised in calledByName.mapIt(it.normalised)

func isExported*(line: string, col: int, name: string): bool =
  ## Whether the declaration of `name` that starts at `col` (0-based) of the line marks it exported (`name*`, or
  ## `` `name`* ``).
  if col < 0 or col >= line.len:
    return false
  var rest = line[col .. ^1]
  if rest.startsWith("`"):
    rest = rest[1 .. ^1]
  if not rest.startsWith(name):
    return false
  rest = rest[name.len .. ^1]
  if rest.startsWith("`"):
    rest = rest[1 .. ^1]
  rest.startsWith("*")

func codeOf*(text: string): seq[string] =
  ## The lines of a Nim source with the comments blanked out (`#`, `##`, `#[ ... ]#`), strings kept: a name in a string
  ## may be code (`fmt"{name}"`).  One line out for each line in.
  var
    inLong = false # a """ string
    blockDepth = 0 # inside #[ ... ]#
  for raw in text.split('\n'):
    var line = newStringOfCap(raw.len)
    var i = 0
    while i < raw.len:
      if blockDepth > 0:
        if raw.continuesWith("]#", i):
          dec blockDepth
          i += 2
        elif raw.continuesWith("#[", i):
          inc blockDepth
          i += 2
        else:
          inc i
        continue
      if inLong:
        if raw.continuesWith("\"\"\"", i):
          inLong = false
          line.add "\"\"\""
          i += 3
        else:
          line.add raw[i]
          inc i
        continue
      let c = raw[i]
      if raw.continuesWith("\"\"\"", i):
        inLong = true
        line.add "\"\"\""
        i += 3
      elif c == '"':
        # to the end of the string ("\"" escapes, except in a raw string: r"..", fmt"..")
        let isRaw = i > 0 and raw[i - 1] in IdentChars
        line.add c
        inc i
        while i < raw.len:
          line.add raw[i]
          if raw[i] == '\\' and not isRaw and i + 1 < raw.len:
            line.add raw[i + 1]
            i += 2
            continue
          if raw[i] == '"':
            if isRaw and i + 1 < raw.len and raw[i + 1] == '"':
              line.add '"'
              i += 2
              continue
            inc i
            break
          inc i
      elif c == '\'' and i + 2 < raw.len and (raw[i + 2] == '\'' or raw[i + 1] == '\\'):
        # a character literal: '#', '\''
        let stop = raw.find('\'', i + 2)
        let e = (if stop < 0: raw.high else: stop)
        line.add raw[i .. e]
        i = e + 1
      elif raw.continuesWith("#[", i) or raw.continuesWith("##[", i):
        inc blockDepth
        i += (if raw[i + 1] == '#': 3 else: 2)
      elif c == '#':
        break
      else:
        line.add c
        inc i
    result.add line

func identifiers*(line: string): seq[string] =
  ## The identifiers of a line of code (in strings too), normalised as Nim compares names.
  var i = 0
  while i < line.len:
    if line[i] in IdentStartChars and (i == 0 or line[i - 1] notin IdentChars):
      var j = i
      while j < line.len and line[j] in IdentChars:
        inc j
      result.add line[i ..< j].normalised
      i = j
    else:
      inc i

func hasUsedPragma*(lines: seq[string], line: int): bool =
  ## Whether the declaration at `line` (1-based, of the code) carries `{.used.}`: its lines up to the one where its body
  ## starts.
  var k = line - 1
  while k < lines.len:
    let l = lines[k]
    let p = l.find("{.")
    if p >= 0:
      let q = l.find(".}", p)
      let inside = l[p + 2 ..< (if q < 0: l.len else: q)]
      if "used" in inside.split({',', ' '}):
        return true
    if l.strip.endsWith("=") or (k > line - 1 + 8) or
        (k >= line and l.len > 0 and l[0] notin Whitespace):
      return false
    inc k
  false

func indentOf(line: string): int =
  line.len - line.strip(trailing = false).len

func bodyEnd*(lines: seq[string], line: int): int =
  ## The last line (1-based) of the declaration at `line`: up to the next line of code that is not indented further.
  let start = indentOf(lines[line - 1])
  result = line
  for k in line ..< lines.len:
    if lines[k].strip.len == 0:
      continue
    if indentOf(lines[k]) <= start:
      break
    result = k + 1

func placeOf*(f, own, tests: string): Place =
  ## Where a use in file `f` is, for a symbol of the file `own`; a use with no file (made by code that has no place:
  ## `fmt`) cannot be placed, so it counts as elsewhere.
  if f == own:
    plOwn
  elif f != "" and f.startsWith(tests & DirSep):
    plTests
  else:
    plElsewhere

func verdictOf*(places: set[Place], isType: bool): Verdict =
  ## What the places of a symbol's uses say.  A type is reported only when nothing uses it: one that is used but not
  ## named elsewhere may still be needed exported (its values are, an exported proc returns it).
  if plElsewhere in places:
    vUsed
  elif places == {}:
    vUnused
  elif isType:
    vUsed
  elif places == {plTests}:
    vTestsOnly
  elif places == {plOwn}:
    vLocal
  else:
    vUsed

# --- running nimsuggest

proc ask(
    nimsuggest, root: string,
    questions: seq[string],
    jobs: int,
    dir: string,
    tag: string,
): seq[Answer] {.raises: [OSError, IOError, ValueError].} =
  ## The answers to the questions, shared between `jobs` processes (the answers are found by what they say, not by
  ## their order: a question that has no answer gives no line).
  let n = max(1, min(jobs, questions.len))
  var procs: seq[Process]
  for k in 0 ..< n:
    var part: seq[string]
    for i in countup(k, questions.high, n):
      part.add questions[i]
    part.add "quit"
    let inFile = dir / fmt"{tag}{k}.in"
    let outFile = dir / fmt"{tag}{k}.out"
    writeFile(inFile, part.join("\n") & "\n")
    let cmd =
      quoteShellCommand(
        [nimsuggest, "--stdin", "-d:ssl", "--nimcache:" & dir / fmt"cache{k}", root]
      ) & " < " & quoteShell(inFile) & " > " & quoteShell(outFile) & " 2> /dev/null"
    procs.add startProcess("/bin/sh", args = ["-c", cmd], options = {poUsePath})
  for k, p in procs:
    discard p.waitForExit()
    p.close()
    for row in readFile(dir / fmt"{tag}{k}.out").splitLines:
      let a = parseAnswer(row)
      if a.isSome:
        result.add a.get

proc findUnused*(
    mains, sources, scanned: seq[string], tests, work: string, jobs: int
): seq[Symbol] {.raises: [OSError, IOError, ValueError].} =
  ## The exported symbols of `sources` and what was found of their uses, in a program whose main files are `mains`;
  ## `scanned` are the files read for their names; a use in a file under the directory `tests` counts as a test's.  The
  ## questions, the answers and nimsuggest's caches go in the directory `work`.  All paths absolute.  A ValueError if
  ## nimsuggest is not there or finds nothing.
  let nimsuggest = findExe("nimsuggest")
  if nimsuggest == "":
    raise newException(ValueError, "nimsuggest is not on the PATH")
  let dir = work
  createDir(dir)
  let root = dir / "root.nim"
  writeFile(
    root,
    "## made by tools/unused.nim: every main file, so that nimsuggest sees every use\n" &
      mains
      .mapIt("import " & relativePath(it, dir).replace('\\', '/').changeFileExt(""))
      .join("\n") & "\n",
  )
  # the code of every file read, once
  var code: Table[string, seq[string]]
  for f in scanned & sources:
    if f notin code:
      code[f] = codeOf(readFile(f))
  var mentions: Table[string, CountTable[string]] # normalised name -> file -> how often
  for f, lines in code:
    for l in lines:
      for id in identifiers(l):
        mentions.mgetOrPut(id, initCountTable[string]()).inc f

  # the exported symbols of the sources, from the compiler's outline
  var found: seq[Symbol]
  var members: Table[(string, string), seq[string]]
    # (file, qualified name of an enum type) -> its values: a use of a value is a use of the type
  var templates: Table[string, seq[(int, int)]]
    # file -> the lines of its templates and macros
  var seen: HashSet[(string, int, int)]
  let outlined =
    ask(nimsuggest, root, sources.mapIt(fmt"outline {it}:1:1"), jobs, dir, "outline")
  if outlined.len == 0:
    raise newException(
      ValueError, fmt"nimsuggest found nothing: does {root} compile (nim check)?"
    )
  for a in outlined:
    if a.kind == "outline" and a.symKind == "skEnumField":
      let i = a.name.rfind('.')
      members.mgetOrPut((a.file, a.name[0 ..< i]), @[]).add a.name[i + 1 .. ^1]
      continue
    if a.kind != "outline" or a.symKind notin kinds or a.file notin code or
        (a.file, a.line, a.col) in seen:
      continue
    seen.incl (a.file, a.line, a.col)
    let text = readFile(a.file).split('\n')
    if a.symKind in ["skTemplate", "skMacro"]:
      templates.mgetOrPut(a.file, @[]).add (a.line, bodyEnd(text, a.line))
    let name = bareName(a.name)
    if not isExported(text[a.line - 1], a.col, name) or hasUsedPragma(text, a.line):
      continue
    found.add Symbol(
      symKind: a.symKind,
      name: name,
      qualified: a.name,
      file: a.file,
      line: a.line,
      col: a.col,
      implicit: isImplicit(name),
    )

  # their uses
  var uses: Table[(string, int, int), seq[(string, int)]]
  var current = none((string, int, int))
  for a in ask(
    nimsuggest,
    root,
    found.mapIt(fmt"use {it.file}:{it.line}:{it.col}"),
    jobs,
    dir,
    "use",
  ):
    case a.kind
    of "def":
      current = some((a.file, a.line, a.col))
      discard uses.hasKeyOrPut(current.get, @[])
    of "use":
      if current.isSome:
        uses[current.get].add (a.file, a.line)
    else:
      discard

  # the declarations of each name in each file, not counted as mentions
  var declared: CountTable[(string, string)]
  for s in found:
    declared.inc (s.file, s.name.normalised)
  for key, values in members:
    for v in values:
      declared.inc (key[0], v.normalised)
  for s in found.mitems:
    let key = (s.file, s.line, s.col)
    let u = uses.getOrDefault(key)
    s.answered = key in uses
    var byUse: set[Place]
    for (f, _) in u:
      byUse.incl placeOf(f, s.file, tests)
    var byName: set[Place]
    for name in @[s.name] & members.getOrDefault((s.file, s.qualified)):
      let n = name.normalised
      if n in mentions:
        for f, k in mentions[n]:
          if f != s.file or k > declared[(s.file, n)]:
            byName.incl placeOf(f, s.file, tests)
    let isType = s.symKind == "skType"
    s.verdict =
      if s.implicit and s.answered and byUse != {}:
        verdictOf(byUse, isType) # (the name of an operator is not worth reading for)
      elif s.implicit:
        vUnused
      else:
        verdictOf(byUse + byName, isType)
    if s.verdict == vLocal:
      for (f, line) in u:
        if f == s.file:
          for (a, b) in templates.getOrDefault(f):
            if line in a .. b:
              s.inTemplate = true
  found

# --- the report

func report*(found: seq[Symbol], project: string): seq[string] =
  ## The lines to print: a group for each verdict that has symbols.
  let groups = [
    (vUnused, false, "unused (delete it)"),
    (vLocal, false, "local only (drop the *)"),
    (vTestsOnly, false, "tests only (the program does not use it)"),
    (vUnused, true, "unchecked (operators and procs Nim calls by name: no use seen)"),
  ]
  var lines: seq[string]
  for (v, implicit, heading) in groups:
    let these = found.filterIt(it.verdict == v and it.implicit == implicit).sortedByIt(
        (it.file, it.line)
      )
    if these.len == 0:
      continue
    if lines.len > 0:
      lines.add ""
    lines.add fmt"{heading}: {these.len}"
    for s in these:
      let where = s.file.dup(removePrefix(project & DirSep)) & ":" & $s.line
      let note = if s.inTemplate: "  (a use is in a template or macro)" else: ""
      lines.add fmt"  {where}  {s.symKind[2 .. ^1].toLowerAscii} {s.name}{note}"
  let unanswered = found.countIt(not it.answered and not it.implicit)
  if unanswered > 0:
    lines.add ""
    lines.add fmt"(nimsuggest did not answer for {unanswered} symbols: they were judged by the code alone)"
  if lines.len == 0:
    lines.add "nothing to report"
  lines

{.pop.} # (the main program reports what goes wrong itself)

when isMainModule:
  proc nimFiles(dir: string): seq[string] =
    try:
      for f in walkDirRec(dir):
        if f.endsWith(".nim"):
          result.add f
    except OSError:
      discard
    result.sort

  proc main(): int =
    var jobs = 4
    let args = commandLineParams()
    var i = 0
    while i < args.len:
      if args[i] == "--jobs" and i + 1 < args.len:
        try:
          jobs = parseInt(args[i + 1])
        except ValueError:
          jobs = 0
        if jobs < 1:
          stderr.writeLine "--jobs takes a whole number above zero"
          return 2
        i += 2
      else:
        stderr.writeLine "usage: unused [--jobs N]"
        return 2
    let project = getCurrentDir()
    let tests = project / "tests"
    var mains = @[project / "src" / "nch.nim"]
    for f in nimFiles(tests):
      if f.parentDir == tests:
        mains.add f # tests/all.nim and the other main files beside it
    for f in nimFiles(project / "tools"):
      if f.parentDir == project / "tools" and f.extractFilename != "unused.nim":
        mains.add f
    let sources = nimFiles(project / "src").filterIt(it.extractFilename != generated)
    let scanned =
      nimFiles(project / "src") & nimFiles(tests) & nimFiles(project / "tools")
    try:
      let lines = report(
        findUnused(
          mains, sources, scanned, tests, project / "build" / "unused-work", jobs
        ),
        project,
      )
      for l in lines:
        stdout.writeLine l
      0
    except CatchableError as e:
      # (the top of a tool: whatever went wrong, said in one line)
      stderr.writeLine "unused: " & e.msg
      2

  quit(main())

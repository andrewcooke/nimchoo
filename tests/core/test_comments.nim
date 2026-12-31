## The comments of the source say what is there: a comment outlives what it names, and no compiler reads it.  What is
## between backticks in one is checked, where it can only be one thing: a file (`lines.nim`), a symbol of a module
## (`line.Line`), a name written as only code is (`messageStyles`), and a command line of `nch`.

import std/[os, sequtils, sets, strutils, tables, unittest]
import nimchoo/core/[globals, manifest, optdoc]
import nimchoo/head
from nimchoo/registry import extensions
import ../support/[sources, testglobals]

type Quoted = tuple[at, text: string]
  ## what is between backticks in a comment, and where

const
  extensionsRead = [".nim", ".js"]
  unpacked = ["map.html", "map.css"]
    ## (the names that files of the program have in the cache)

func marker(path: string): string =
  (if path.endsWith(".js"): "//" else: "#")

func parted(line, marker: string): (string, string) =
  ## The code of a line, and its comment: from a marker that starts the line or follows a space.
  var at = line.find(marker)
  while at >= 0:
    let after = line[at .. ^1].strip(trailing = false, chars = {'#', '/'})
    if (at == 0 or line[at - 1] == ' ') and (after.len == 0 or after[0] in {' ', '!'}):
      return (line[0 ..< at], after)
    at = line.find(marker, at + 1)
  (line, "")

func words(text: string): seq[string] =
  text.split(AllChars - IdentChars).filterIt(it.len > 0)

func isHumped(word: string): bool =
  ## Whether it is written as only code is: `messageStyles`.
  word.len > 2 and word[0 .. 1].allCharsInSet({'a' .. 'z'}) and
    word.anyIt(it in {'A' .. 'Z'})

var
  quoted: seq[Quoted]
  code: HashSet[string] # (every word of code)
  files: HashSet[string]
  modules: Table[string, string] # (the text of the modules of a name, together)
for path in walkDirRec(repository, relative = true):
  if path.split({'/', '\\'})[0] in ["src", "tests", "tools", "dev"]:
    files.incl path.extractFilename
for dir in ["src", "tests", "tools"]:
  for s in sources(dir, extensionsRead):
    let (_, name, ext) = s.path.splitFile
    if ext == ".nim":
      modules.mgetOrPut(name, "").add s.text
    for n, line in pairs(s.text.splitLines):
      let (own, comment) = line.parted(s.path.marker)
      for w in own.words:
        code.incl w
      let pieces = comment.split('`')
      for k in countup(1, pieces.high - 1, 2):
        quoted.add (s.path & ":" & $(n + 1), pieces[k])

template refuse(wrong: seq[Quoted]) =
  ## All that is wrong is said, not only the first (a template, so that the test it is in fails).
  for (at, text) in wrong:
    checkpoint at & ": " & text
  check wrong.len == 0

suite "comments name what there is":
  test "a file":
    var wrong: seq[Quoted]
    for (at, text) in quoted:
      let name = text.extractFilename
      if name.words.len == 2 and name.words[0] & "." & name.words[1] == name and
          name.splitFile.ext in [".nim", ".js", ".sql", ".html", ".css", ".cdn"] and
          name notin unpacked:
        if name notin files:
          wrong.add (at, text)
    refuse wrong
  test "a symbol of a module":
    var wrong: seq[Quoted]
    for (at, text) in quoted:
      let parts = text.split('(')[0].extractFilename.split('.')
      if parts.len == 2 and parts.allIt(it.len > 0 and it.allCharsInSet(IdentChars)) and
          parts[0] in modules and
          parts[1] notin ["nim", "js", "sql", "html", "css", "cdn", "db"]:
        if parts[1] notin modules[parts[0]].words:
          wrong.add (at, text)
    refuse wrong
  test "a name of code":
    var wrong: seq[Quoted]
    for (at, text) in quoted:
      for w in text.words:
        if w.isHumped and w notin code:
          wrong.add (at, w)
    refuse wrong
  test "a command of `nch`, with options that it has, and no word if it takes none":
    var g = testGlobals("")
    g.extensions = extensions
    var docs: Table[string, ArgsDoc]
    for c in allCommands:
      docs[c.name] = c.args(g)
    var wrong: seq[Quoted]
    for (at, text) in quoted:
      let typed = text.split('|')[0].splitWhitespace.mapIt(it.strip(chars = {'[', ']'}))
      if typed.len < 2 or typed[0] != "nch" or typed[1].len == 0 or
          not typed[1].allCharsInSet({'a' .. 'z'}):
        continue
      if typed[1] == "packages": # (it is `nch`'s own, and describes itself)
        continue
      let known = docs.getOrDefault(typed[1])
      let unknown = typed[2 .. ^1].anyIt(
        it.startsWith("--") and
          it.split('=')[0] notin known.options.mapIt(it.names).concat
      )
      let word =
        typed.len > 2 and typed[2].len > 0 and typed[2][0] in {'a' .. 'z'} and
        known.positional.name.len == 0
      if typed[1] notin docs or unknown or word:
        wrong.add (at, text)
    refuse wrong

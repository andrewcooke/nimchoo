## What was given by hand, kept as the `nch` commands that give it again: a script beside the database (`nch.db.sh`),
## which `db --delete` leaves, and which `nch` runs before and after every import (`head.nim`): before, as an import
## uses some (the FTHR, the landmarks), and after, as others are about what it brings (a climb renamed, a ride retired).
##
## * The script is not made from the database, which may lack what a line is about: each command that changes a setting
##   changes its line (`keep`, `forget`).  **A line is known by its first words** (its key: `nch users --edit default
##   --fthr`), and what follows is what was given; so no more than the commands is written.
## * A line can be run any number of times: a command says "nothing to do" where it is done already, and that is not a
##   failure.  Nor is what it is about not being there yet: the command says so with `g.notThere`, which is counted.
## * What is written is what the words came to (a position, not `return`; an instant in UTC; where a climb starts and
##   finishes), so that it means the same later.  Selections are not kept.
## * While the script is run (`Globals.repeating`) it is not changed.
##
## Lines that are not commands of `nch` (comments) are left as they are.

import std/[options, os, sequtils, strutils]
import ../../../core/[globals, markup]
import ../../library/atomic/atomic

{.push raises: [].}

type
  Setting* = seq[string] ## a command after `nch`, a word each

  Entry = object ## a line of the script
    text: string
    words: Setting ## none: it is not a command

const
  program = "nch"
  header = [
    "# Settings given by hand, as the commands that give them again.  Kept by nch, which runs",
    "# them before and after every import; `nch db --delete` leaves this file.", "",
  ]

func scriptPath*(db: string): string =
  ## The script of the database at the path.
  db & ".sh"

func wordsOf*(line: string): Option[Setting] =
  ## The words of a line, as a shell reads them (quotes, and the backslash); none if a quote is not closed.
  var words: Setting
  var word = ""
  var (inWord, quote, escaped) = (false, '\0', false)
  for c in line:
    if escaped:
      word.add c
      escaped = false
    elif c == '\\' and quote != '\'':
      escaped = true
      inWord = true
    elif quote != '\0':
      if c == quote:
        quote = '\0'
      else:
        word.add c
    elif c in {'\'', '"'}:
      quote = c
      inWord = true
    elif c in Whitespace:
      if inWord:
        words.add word
        word = ""
        inWord = false
    else:
      word.add c
      inWord = true
  if quote != '\0' or escaped:
    return none(Setting)
  if inWord:
    words.add word
  some(words)

func quoted(word: string): string =
  ## The word as a shell reads it: as it is where that is safe (as a position is), for the script is read by people.
  const safe = Letters + Digits + {'-', '_', '.', '/', ',', ':', '+', '=', '%', '@'}
  if word.len > 0 and word.allCharsInSet(safe):
    word
  else:
    quoteShellPosix(word)

func lineOf(words: Setting): string =
  (@[program] & words).map(quoted).join(" ")

func entriesOf(text: string): seq[Entry] =
  for line in text.strip(leading = false).splitLines:
    let words = (if line.startsWith(program & " "): wordsOf(line)
    else: none(Setting))
    result.add Entry(text: line, words: words.get(@[program])[1 .. ^1])

func textOf(entries: seq[Entry]): string =
  entries.mapIt(it.text & "\n").join

func startsWith(words, key: Setting): bool =
  words.len >= key.len and words[0 ..< key.len] == key

proc read(db: string): seq[Entry] {.raises: [IOError].} =
  let path = scriptPath(db)
  if fileExists(path):
    entriesOf(readFile(path))
  else:
    header.mapIt(Entry(text: it))

proc commandsOf*(db: string): seq[Setting] {.raises: [IOError].} =
  ## The commands of the script, in order.
  read(db).filterIt(it.words.len > 0).mapIt(it.words)

func kept(g: Globals, db: string): bool =
  ## Whether what is given is kept: not while the script itself is run, nor for a database in memory.
  g.repeating.isNil and db != ":memory:"

proc edit(
    g: Globals, db: string, change: proc(entries: seq[Entry]): seq[Entry] {.raises: [].}
) =
  if not g.kept(db):
    return
  try:
    let was = read(db)
    let now = change(was)
    if now != was:
      writeAtomic(scriptPath(db), textOf(now))
  except IOError, OSError:
    g.warn ~"what was given is done, but it could not be kept for the next database in <file {scriptPath(db)}>: {getCurrentExceptionMsg()}"

proc keep*(g: Globals, db: string, key: Setting, values: Setting = @[], first = false) =
  ## The line known by `key` says `values`: in the place of the one there was, else last (or, `first`, before the other
  ## commands: what they say depends on it).
  let entry = Entry(text: lineOf(key & values), words: key & values)
  proc change(entries: seq[Entry]): seq[Entry] =
    var done = false
    for e in entries:
      if e.words.startsWith(key):
        if not done:
          result.add entry
        done = true
      else:
        if first and not done and e.words.len > 0:
          result.add entry
          done = true
        result.add e
    if not done:
      result.add entry

  g.edit(db, change)

proc reword*(
    g: Globals, db: string, each: proc(words: Setting): Setting {.raises: [].}
) =
  ## Each command becomes what `each` makes of it (none: it goes).
  proc change(entries: seq[Entry]): seq[Entry] =
    for e in entries:
      let words = (if e.words.len > 0: each(e.words) else: @[])
      if words == e.words:
        result.add e
      elif words.len > 0:
        result.add Entry(text: lineOf(words), words: words)

  g.edit(db, change)

proc forget*(g: Globals, db: string, key: Setting) =
  ## The line known by `key` goes: what it gave was taken back.
  proc each(words: Setting): Setting =
    if words.startsWith(key):
      @[]
    else:
      words

  g.reword(db, each)

proc valuesOf(db: string, key: Setting): Setting =
  ## What the line known by `key` says (none: there is no such line).
  try:
    for words in commandsOf(db):
      if words.startsWith(key):
        return words[key.len .. ^1]
  except IOError:
    discard # (`edit`, which reads it too, says so)

proc keeps*(g: Globals, db: string, key: Setting, value: string): bool =
  ## Whether the line known by `key`, which says a list, has the value.
  g.kept(db) and value in valuesOf(db, key)

proc keepAmong*(g: Globals, db: string, key, add, drop: Setting) =
  ## The line known by `key` says a list: with `add` in it and `drop` not, each once, in order.  With none it goes.
  if not g.kept(db):
    return
  let values = valuesOf(db, key)
  let now = (values & add).filterIt(it notin drop).deduplicate
  if now.len > 0:
    g.keep(db, key, now)
  elif values.len > 0:
    g.forget(db, key)

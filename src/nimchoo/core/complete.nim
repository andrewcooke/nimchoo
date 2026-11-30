## Tab completion: what a shell may offer for the word being typed, given the words before it.  Everything here is made
## from the options' descriptions (`OptDoc`: names, whether a value follows, what completes it), so the shell offers what
## the parser accepts and no list is kept twice.  The command line is `nch [HEAD OPTIONS] COMMAND [OPTIONS]`: the head
## options (`--db`, `--user`) come first, then a command, whose arguments are those it declares (`CommandDecl.args`).
##
## What is offered: the commands, the options (names; the long ones unless the word starts with a single `-`), the words
## of an option whose values are a fixed list, file names for an option that takes a file (said to the shell, which
## knows files better than we do), and for a word that is not an option what the command's positional says (the subjects
## of a view, files for `nch import`), with the options too when nothing is typed yet, until it has as many as it may.
## A command with modes (`ArgsDoc.modes`, `core/modes`) is offered only what can still fit one that is shown, and not an
## option given already (but a list).  Nothing is offered where nothing is known (an unknown option, an unknown command): the shell then has nothing to say,
## and that is not an error.  The values that come from the
## database are the option's own (`Completion.provide`): it is asked, with the `Globals` the caller made (read-only), and
## an error from it is no offer.
##
## No printing and no files of its own (`completion.nim` is the command); the providers read the database.

import std/[algorithm, options, sequtils, strutils]
import ./[errors, globals, manifest, modes, optdoc]

{.push raises: [].}

type
  OfferKind* = enum
    okWords ## these words, which the shell may filter further
    okFiles ## file names: the shell knows them

  Offer* = object ## What to offer for the word being typed.
    case kind*: OfferKind
    of okWords:
      words*: seq[string] ## the ones that start with the word typed, each once
    of okFiles:
      discard

func nothing(): Offer =
  Offer(kind: okWords)

func withPrefix(words: openArray[string], prefix: string): Offer =
  ## The words that start with `prefix`, each once, in order.
  Offer(kind: okWords, words: words.filterIt(it.startsWith(prefix)).deduplicate)

func isOption(word: string): bool =
  word.len > 1 and word.startsWith("-")

func findDoc(docs: seq[OptDoc], name: string): int =
  ## Which option has this name, -1 if none.
  for k, d in docs:
    if name in d.names:
      return k
  -1

proc offerOf(c: Completion, g: Globals, typed: string): Offer =
  ## What a completion offers for the word typed.  A provider that cannot say (no database, a database of another version,
  ## a lock) offers nothing: that is the one place the tab key turns an error into silence.
  case c.kind
  of ckNone:
    nothing()
  of ckDynamic:
    try:
      Offer(kind: okWords, words: c.provide(g, typed).deduplicate)
    except StoreError:
      nothing()
  of ckFile:
    Offer(kind: okFiles)
  of ckWords:
    c.words.withPrefix(typed)

proc valueOffer(d: OptDoc, g: Globals, typed: string): Offer =
  ## What may be the value of this option.
  d.completion.offerOf(g, typed)

func takesNext(d: OptDoc, word: string): bool =
  ## Whether `word`, right after the option `d`, is its value.
  case d.arity
  of aFlag, aList:
    false
  of aOne:
    true
  of aOptional:
    not word.isOption

func optionNames(docs: seq[OptDoc], typed: string, offered: seq[bool] = @[]): Offer =
  ## The names of the options that start with `typed` (of those `offered` says, if it is given: one for each).  Before
  ## anything is typed only the long ones are offered: the short ones are for people who know them.
  var names: seq[string]
  for k, d in docs:
    if offered.len > 0 and not offered[k]:
      continue
    for n in d.names:
      if typed.len > 0 or n.startsWith("--"):
        names.add n
  names.withPrefix(typed)

func normalise(words: seq[string]): seq[string] =
  ## Bash gives `--tags=spo` as three words, `--tags`, `=` and `spo` (it breaks words at `=`).  The `=` is not a word of
  ## ours: it goes, and one at the very end (the cursor is just after it) leaves an empty word being typed.
  for k, w in words:
    if w == "=" and k > 0 and words[k - 1].isOption:
      if k == words.high:
        result.add ""
    else:
      result.add w

proc scan(args: ArgsDoc, g: Globals, done: seq[string], typed: string): Offer =
  ## What the word being typed may be, after these words of a command: an option, the value of the option before it, or a
  ## positional.  A word that is not an option is the value the option before it wants, else one more value of a list
  ## option, else a positional.
  let docs = args.options
  var
    waiting = -1 ## the option that must have its value next
    listing = -1 ## the option whose list of values we are in
    given = 0 ## the positionals typed already
    seen: Typed ## what is given, for the modes
  for w in done:
    let was = waiting
    waiting = -1
    if was >= 0 and docs[was].takesNext(w):
      discard # (the value)
    elif not w.isOption:
      if listing < 0:
        inc given
    elif w.isOption:
      listing = -1
      let k = docs.findDoc(w)
      if k >= 0:
        seen.options.add (k, w)
        case docs[k].arity
        of aFlag:
          discard
        of aOne, aOptional:
          waiting = k
        of aList:
          listing = k
  seen.positionals = given
  # with modes, only what can still fit a mode that is shown, and not an option given already (but a list)
  let grammar =
    if args.modes.len > 0:
      some(grammarOf(args))
    else:
      none(Grammar)
  var offered: seq[bool]
  if grammar.isSome:
    for k, d in docs:
      offered.add (d.arity == aList or not seen.options.anyIt(it[0] == k)) and
        grammar.get.stillOpen(seen, k)
  if waiting >= 0 and not (docs[waiting].arity == aOptional and typed.startsWith("-")):
    docs[waiting].valueOffer(g, typed)
  elif typed.startsWith("-"):
    docs.optionNames(typed, offered)
  elif listing >= 0:
    docs[listing].valueOffer(g, typed)
  else:
    let p = args.positional
    let room =
      p.completion.kind != ckNone and (
        if grammar.isSome:
          grammar.get.positionalOpen(seen)
        else:
          p.most.isNone or given < p.most.get
      )
    if not room:
      docs.optionNames(typed, offered)
    elif typed.len > 0 or p.completion.kind == ckFile:
      p.completion.offerOf(g, typed)
    else:
      # (nothing typed: what may come here, then the options)
      let here = p.completion.offerOf(g, typed)
      Offer(kind: okWords, words: here.words & docs.optionNames(typed, offered).words)

proc complete*(
    head: seq[OptDoc], commands: seq[CommandDecl], g: Globals, line: seq[string]
): Offer =
  ## What to offer for the last word of `line`, the words after `nch` up to the one being typed (which may be empty).
  ## `head` describes the options that come before the command; `g` is for the commands that need it to say what their
  ## options are (those that other packages add to).
  let words = line.normalise
  if words.len == 0:
    return nothing()
  let typed = words[^1]
  let done = words[0 ..< words.high]
  var
    at = 0 ## the word that should be the command
    waiting = -1
  while at < done.len:
    let w = done[at]
    let was = waiting
    waiting = -1
    if was >= 0 and head[was].takesNext(w):
      discard # (the value)
    elif w.isOption:
      let k = head.findDoc(w)
      if k < 0:
        return nothing()
      if head[k].arity in {aOne, aOptional}:
        waiting = k
    else:
      break
    inc at
  if at >= done.len:
    # still among the options before the command
    if waiting >= 0 and not (head[waiting].arity == aOptional and typed.startsWith("-")):
      return head[waiting].valueOffer(g, typed)
    if typed.startsWith("-"):
      return head.optionNames(typed)
    return commands.mapIt(it.name).sorted.withPrefix(typed)
  let named = commands.filterIt(it.name == done[at])
  if named.len == 0 or named[0].args.isNil:
    return nothing()
  named[0].args(g).scan(g, done[at + 1 .. ^1], typed)

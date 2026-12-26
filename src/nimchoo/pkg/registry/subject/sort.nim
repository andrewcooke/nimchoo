## The order of a subject's things (`--sort KEY...`): the keys a subject offers, read from the command line, and the
## order they make as SQL.  Each key has one direction, the better first; a thing with no value for a key is last.  A
## selection keeps the order it was listed in when it was chosen, as each thing's place in it, not as the keys: nothing
## is worked out again when it is read.

import std/[options, sequtils, strformat, strutils]
import ../../../core/[complete, globals, line, markup, optdoc]
import ../../library/args/args
import ../../resource/db/sqltext
import ./steps

{.push raises: [].}

type
  SortKey* = object
    name*: string
      ## as typed: "distance"; a prefixed key has something after a colon ("tag:bike")
    help*: Line ## what it orders by: `~"the longest first"`
    descending*: bool ## the larger value is the better
    case prefixed*: bool
    of false:
      sql*: Sql ## the value of a row of the subject's query (null: none)
    of true:
      takes*: string ## what follows the colon, as the usage shows it: "PREFIX"
      offers*: Completion ## what the shell offers for it
      valueOf*: proc(prefix, slot: string): Sql {.nimcall, noSideEffect, raises: [].}
        ## the value for the prefix; `slot` names its values uniquely in the query

  SortBy* = object ## one key of an order, as given
    key*: SortKey
    prefix*: string
      ## what follows the colon ("bike" of "tag:bike"); a key without a prefix has none
    resolved*: Option[Sql]
      ## its SQL, worked out with the database before the order is used (a value of one item: `values.resolvedKey`)
    reversed*: bool ## the worse first (`--reverse`), those with none still last

  Sorting* = seq[SortBy] ## the keys, the first counts most; never empty

func `==`*(a, b: SortKey): bool =
  ## The same key: a subject's keys are known by their names.
  a.name == b.name and a.prefixed == b.prefixed

func reversed*(order: Sorting): Sorting =
  ## Every key the other way round (the worse first), those with none still last.
  order.mapIt(
    SortBy(
      key: it.key, prefix: it.prefix, resolved: it.resolved, reversed: not it.reversed
    )
  )

func `$`*(s: SortBy): string =
  ## As typed: "distance", "tag:bike".
  if s.key.prefixed:
    fmt"{s.key.name}:{s.prefix}"
  else:
    s.key.name

func typed(key: SortKey): string =
  if key.prefixed:
    fmt"{key.name}:{key.takes}"
  else:
    key.name

func sortingOf*(keys: seq[SortKey], words: seq[string]): Option[Sorting] =
  ## The order the words say; none if one is not a key (`sortProblem` says which).
  var order: Sorting
  for w in words:
    let (name, prefix) =
      if ':' in w:
        let at = w.find(':')
        (w[0 ..< at], some(w[at + 1 .. ^1]))
      else:
        (w, none(string))
    let found = keys.filterIt(it.name == name.toLowerAscii)
    if found.len == 0 or found[0].prefixed != prefix.isSome or
        (prefix.isSome and prefix.get.len == 0):
      return none(Sorting)
    order.add SortBy(key: found[0], prefix: prefix.get(""))
  some(order)

func sortProblem*(keys: seq[SortKey], words: seq[string]): Line =
  ## What is wrong with the words of `--sort`.
  let bad = words.filterIt(sortingOf(keys, @[it]).isNone)
  doAssert bad.len > 0
  let known = keys.mapIt(typed(it)).join(" ")
  ~"'{bad[0]}' is not a key to sort by (they are {known})"

type TieBreak* = seq[tuple[column: string, descending: bool]]
  ## what decides between things the keys leave equal, the last a unique number (so the order is always the same)

func valueSql(s: SortBy, slot: string): Sql =
  if s.resolved.isSome:
    s.resolved.get
  elif s.key.prefixed:
    s.key.valueOf(s.prefix, slot)
  else:
    s.key.sql

func orderSql*(order: Sorting, tieBreak: TieBreak, backwards = false): Sql =
  ## What follows `order by`: each key's value, the better first (the worse, if it is `reversed`) and none last, then
  ## `tieBreak`; `backwards`, all the other way round (the last first: `--last`).
  doAssert order.len > 0 and tieBreak.len > 0
  func way(descending: bool): string =
    if descending != backwards: " desc" else: " asc"
  let nulls = if backwards: " nulls first, " else: " nulls last, "
  for k, s in order:
    result =
      result & valueSql(s, fmt"sort{k}") & way(s.key.descending != s.reversed) & nulls
  result = result & tieBreak.mapIt(it.column & way(it.descending)).join(", ")

proc completeSort*(keys: seq[SortKey], g: Globals, typed: string): seq[string] =
  ## What the shell offers for a word of `--sort`: the keys that start with it, a prefixed one with its colon; and after
  ## the colon, what the key offers there.
  for k in keys:
    let start = k.name & (if k.prefixed: ":" else: "")
    if k.prefixed and typed.toLowerAscii.startsWith(start):
      let offer = k.offers.offerOf(g, typed[start.len .. ^1])
      doAssert offer.kind == okWords, "a key of `--sort` takes no file"
      result.add offer.words.mapIt(start & it)
    elif start.startsWith(typed.toLowerAscii):
      result.add start

func sortHelp(w: Words, keys: seq[SortKey], default: string): Line =
  var each: Line
  for k, key in keys:
    if k > 0:
      each.add span(", ")
    each.add ~"`{typed(key)}` (" & key.help & ~")"
  ~"list the {w.things} in the order of the KEYs, the first counting most and each the better first: " &
    each &
    ~".  The first is at the top.  The default is `{default}`; with `--select`, the {w.selection} keeps the order"

template sortOption*(
    P: typedesc, w: Words, keys: seq[SortKey], default: string, offers: Completion
): Opt[P] =
  ## `--sort KEY...`, for the parse state `P` (which has a field `sortWords: seq[string]`, read by `sortingOf`).
  listOption[P](
    ["--sort"],
    proc(p: var P, name: string, values: seq[string]): Problem {.nimcall.} =
      p.sortWords.add values
      fine,
    "KEY...",
    sortHelp(w, keys, default),
    completion = offers,
  )

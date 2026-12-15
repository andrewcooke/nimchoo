## How a climb is shown by name.  Names need not be unique: climbs that share a name (without regard to case) are shown
## with their number as a subscript, "Farellones₃", and only when the name is shared.  The number is kept with the climb
## (`segment.name_n`, given when the climb gets its name: the next one among those with that name) and never changes, so
## "Farellones₃" is always the same climb.  A climb not yet named (offline, say) is "not yet named", with no number.  What a person types is "Farellones₃" or
## "Farellones 3" or "Farellones3" (`ordinalForms`).

import std/[options, strutils, tables, unicode]
import ../../library/fold/fold

{.push raises: [].}

const
  notYetNamed* = "not yet named" ## (a run that may use the network names it)
  subscriptDigits =
    ["₀", "₁", "₂", "₃", "₄", "₅", "₆", "₇", "₈", "₉"]

type Shown* = object
  id*: int64
  name*: Option[string] ## none if it is not yet named
  n*: int ## its number among the climbs with that name (if it has one)

func groupKey(name: string): string =
  ## What climbs of one name share (case and accents folded): the key of their numbering.
  foldText(name.strip)

func subscriptNumber*(n: int): string =
  ## 12 -> "₁₂".
  for c in $n:
    result.add subscriptDigits[ord(c) - ord('0')]

func endsWithSubscript*(s: string): bool =
  ## Whether the text ends in a subscript digit (the program adds those; a name given by a person may not).
  if s.len == 0:
    return false
  var last = Rune(0)
  for r in s.runes:
    last = r
  int(last) in 0x2080 .. 0x2089

func withoutSubscript*(s: string): string =
  ## "Morro La Cabra₁₂" -> "Morro La Cabra".
  var rs: seq[Rune]
  for r in s.runes:
    rs.add r
  var k = rs.len
  while k > 0 and int(rs[k - 1]) in 0x2080 .. 0x2089:
    dec k
  $rs[0 ..< k]

func displayNames*(climbs: openArray[Shown]): seq[string] =
  ## One text per climb, in the order given.
  var sizes = initCountTable[string]()
  for c in climbs:
    if c.name.isSome:
      sizes.inc groupKey(c.name.get)
  result = newSeq[string](climbs.len)
  for i, c in climbs:
    result[i] =
      if c.name.isNone:
        notYetNamed
      elif sizes[groupKey(c.name.get)] > 1:
        c.name.get.strip & subscriptNumber(c.n)
      else:
        c.name.get.strip

func digitKind(r: Rune): int =
  ## 1 for a digit, 2 for a subscript digit, 0 for neither: a subscript after a digit starts another number (the number
  ## of a climb whose name ends in one: `Curva 14₅`).
  if int(r) in ord('0') .. ord('9'):
    1
  elif int(r) in 0x2080 .. 0x2089:
    2
  else:
    0

func holdsTyped*(shown, typed: string): bool =
  ## Whether a name as shown holds a typed text (both folded): anywhere in it, except that a number the text ends in is
  ## the whole of a number there ("farellones₁" is not in "farellones₁₂", "ruta 6" is not in "ruta 60", but "curva 14" is
  ## in "curva 14₅").
  let ending =
    if typed.len > 0:
      typed.lastRune(typed.high)[0].digitKind
    else:
      0
  var at = shown.find(typed)
  while at >= 0:
    let after = at + typed.len
    if ending == 0 or after >= shown.len or shown.runeAt(after).digitKind != ending:
      return true
    at = shown.find(typed, at + 1)
  false

func ordinalForms*(text: string): seq[string] =
  ## The ways to read what a person typed: as it is, and, if it ends in a number ("Farellones 3", "Farellones3"), with
  ## that number as a subscript ("Farellones₃").  (Both, because a name can really end in a number: "Ruta 60".)
  let t = text.strip
  result = @[t]
  var i = t.len
  while i > 0 and t[i - 1] in {'0' .. '9'}:
    dec i
  if i < t.len and i > 0:
    let stem = t[0 ..< i].strip(leading = false)
    if stem.len > 0:
      try:
        result.add stem & subscriptNumber(parseInt(t[i .. ^1]))
      except ValueError:
        discard

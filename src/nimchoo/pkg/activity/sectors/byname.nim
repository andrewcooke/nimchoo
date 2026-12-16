## Sectors of a kind found by name, as they are shown ("Farellones₂", the kept number included, which `displayNames`
## makes in code, so the names are matched here and not in SQL): one by the whole name (`nch climbs --edit NAME`), those
## whose name holds a text (`--names`, `nch activities --climbs`), and the names and words offered to complete them.
## Case and accents do not matter, and "farellones 2" and "farellones2" mean "farellones₂" (`ordinalForms`).  Only the
## sectors of the kind are looked at: a climb's command never finds a segment.

import std/[algorithm, sequtils, sets, strformat, strutils, tables]
import ../../../core/[errors, globals]
import ../../library/fold/fold
import ../../resource/db/[sqltext, statement, store]
import ./[display, kinds, shown]

{.push raises: [].}

proc namesOf(st: Store, k: SectorKind): Table[int64, string] {.raises: [StoreError].} =
  ## The shown names of the sectors of the kind.
  let all = shownNames(st)
  for id in st.db.query(int64, k.members):
    result[id] = all.getOrDefault(id, notYetNamed)

proc findShown*(
    st: Store, k: SectorKind, shown: string
): int64 {.raises: [StoreError].} =
  ## The sector of the kind with that name as shown (without regard to case); "Farellones₃", "Farellones 3" and
  ## "Farellones3" all mean the third climb called Farellones.  An error that says what to type if the name is shared
  ## and was given without its number, or if there is no such sector.
  let wants = ordinalForms(shown).mapIt(foldText(it))
  var found: seq[int64]
  var sharing: seq[string]
  for id, text in namesOf(st, k):
    let t = foldText(text)
    if t in wants:
      found.add id
    elif endsWithSubscript(text) and withoutSubscript(t) == wants[0]:
      sharing.add text
  if found.len == 1:
    return found[0]
  if found.len > 1:
    raiseStore(fmt"more than one {k.one} is called '{shown}'")
  if sharing.len > 0:
    sharing.sort()
    raiseStore(
      fmt"'{shown}' is shared by {sharing.len} {k.name}: say which one: " &
        sharing.join(", ")
    )
  raiseStore(
    fmt"no {k.one} is called '{shown}' (see `nch {k.name} --all` for the names)"
  )

proc shownName*(st: Store, id: int64): string {.raises: [StoreError].} =
  ## The name of the sector as shown (with its number), or "not yet named".
  shownNames(st).getOrDefault(id, notYetNamed)

type NamedSectors* = tuple[text: string, ids: seq[int64]]
  ## the sectors a text typed by the user meant (none: no sector has it)

proc sectorsNamed*(
    st: Store, k: SectorKind, texts: seq[string], retiredToo: bool
): seq[NamedSectors] {.raises: [StoreError].} =
  ## Match typed texts to the sectors of the kind: the one rule for `--names` and `activities --climbs`.  A sector's name
  ## as shown holds the text, a number the text ends in being a whole number (`holdsTyped`).  Retired sectors only with
  ## `retiredToo`.  The ids of each text are in the kind's own order.
  let names = shownNames(st)
  let ids = st.db.query(
    int64,
    sqlOf("select s.id from ") & k.source &
      sqlOf(
        " where " & (if retiredToo: "1" else: "s.retired = 0") & " order by " &
          k.naturalSql
      ),
  )
  for t in texts:
    let wanted = ordinalForms(t).mapIt(foldText(it))
    var hits: seq[int64]
    for id in ids:
      let shown = foldText(names.getOrDefault(id, ""))
      if wanted.anyIt(holdsTyped(shown, it)):
        hits.add id
    result.add (t, hits)

func noneNamed*(k: SectorKind, text: string, retiredToo: bool): string =
  ## The error when no sector of the kind matches a text (`sectorsNamed`).
  let which =
    if retiredToo:
      "no " & k.one
    else:
      "no " & k.one & " that is not retired"
  fmt"{which} has '{text}' in its name (`nch {k.name} --all` lists them)"

proc named*(
    st: Store, k: SectorKind, texts: seq[string], retired = false
): seq[int64] {.raises: [StoreError].} =
  ## The sectors of the kind whose name holds any of the texts, in the kind's own order: those not retired, or
  ## (`retired`) those retired.  A text that none has is an error, as in `activities --climbs`.
  var found: HashSet[int64]
  for (t, hits) in sectorsNamed(st, k, texts, retiredToo = retired):
    if hits.len == 0:
      raiseStore(noneNamed(k, t, retiredToo = retired))
    for id in hits:
      found.incl id
  for id in st.db.query(
    int64,
    sqlOf("select s.id from ") & k.source &
      sqlOf(" where s.retired = :retired order by " & k.naturalSql).with(
        "retired", ord(retired)
      ),
  ):
    if id in found:
      result.add id

proc completeNames*(
    g: Globals, k: SectorKind, typed: string
): seq[string] {.raises: [StoreError].} =
  ## The names of the sectors of the kind (as shown) that start with `typed`, in order.
  let st = openStore(g)
  defer:
    st.close()
  let want = foldText(typed)
  for _, name in namesOf(st, k):
    if name.len > 0 and foldText(name).startsWith(want):
      result.add name
  result = result.sortedByIt((foldText(it), it))

proc completeWords*(
    g: Globals, k: SectorKind, typed: string
): seq[string] {.raises: [StoreError].} =
  ## The words of the names of the sectors of the kind that start with `typed`, in order.
  let st = openStore(g)
  defer:
    st.close()
  let want = foldText(typed)
  for _, name in namesOf(st, k):
    for word in name.splitWhitespace:
      if foldText(word).startsWith(want):
        result.add word
  result = result.sortedByIt((foldText(it), it))

## A climb found by the name `nch climbs --all` shows for it, number (subscript) and all (changing it: `segments/edit`).

import std/[algorithm, sequtils, strutils, tables]
import ../../../core/errors
import ../../library/fold/fold
import ../../resource/db/store
import ../segments/[display, shown]

{.push raises: [].}

proc findShown*(st: Store, shown: string): int64 {.raises: [StoreError].} =
  ## The climb with that name as shown (without regard to case); "Farellones₃", "Farellones 3" and "Farellones3" all
  ## mean the third climb called Farellones.  An error that says what to type if the name is shared and was given
  ## without its number, or if there is no such climb.
  let wants = ordinalForms(shown).mapIt(foldText(it))
  let names = shownNames(st)
  var found: seq[int64]
  var sharing: seq[string]
  for id, text in names:
    let t = foldText(text)
    if t in wants:
      found.add id
    elif endsWithSubscript(text) and withoutSubscript(t) == wants[0]:
      sharing.add text
  if found.len == 1:
    return found[0]
  if found.len > 1:
    raiseStore("more than one climb is called '" & shown & "'")
  if sharing.len > 0:
    sharing.sort()
    raiseStore(
      "'" & shown & "' is shared by " & $sharing.len & " climbs: say which one: " &
        sharing.join(", ")
    )
  raiseStore(
    "no climb is called '" & shown & "' (see `nch climbs --all` for the names)"
  )

proc shownName*(st: Store, id: int64): string {.raises: [StoreError].} =
  ## The name of the climb as shown (with its number), or "not yet named".
  shownNames(st).getOrDefault(id, notYetNamed)

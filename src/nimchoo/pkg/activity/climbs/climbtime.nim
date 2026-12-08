## A ride's time up a climb, as a value of the activities of one item, the climb (`subject/values`): `nch activities
## --climb-time farellones₂ ..1h50m` (the rides with an effort on it under 1h50m), `--sort climb-time:farellones₂` (the
## fastest first: the ranking on the climb).  Its figures are the rides' efforts on the climb (`effort`, of `segments`), a
## ride that went up twice having two.  The climb is one climb, never several, so that a figure is never of another climb:
## a name that means several is an error that lists them (designed with the author, 2026-12-07, dev/values.md).

import std/[options, sequtils, strformat, strutils, tables, unicode]
import ../../../core/[errors, extension, markup, optdoc]
import ../../library/fold/fold
import ../../library/ui/units
import ../../resource/db/[sqltext, statement, store]
import ../../spine/user/session
import ../../registry/subject/values
import ../segments/[display, shown]
import ./[chosen, completion, describe, report]

{.push raises: [].}

func typedForm(shown: string): string =
  ## A name as shown, as it may be typed: "Farellones₂" is "farellones 2".
  var stem, digits: string
  for r in shown.runes:
    let c = int(r)
    if c >= 0x2080 and c <= 0x2089:
      digits.add char(ord('0') + c - 0x2080)
    else:
      stem.add $r
  (if digits.len > 0: stem & " " & digits else: stem).toLowerAscii

proc candidates(st: Store, ids: seq[int64]): seq[string] {.raises: [StoreError].} =
  ## Each climb with its size, the biggest first: "Farellones₃ (14.5km, +1052m)"; and its name as shown, first.
  let names = shownNames(st)
  for (id, lengthM, gainM) in st.db.query(
    (int64, float, float),
    "select s.id, s.length_m, c.gain_m from segment s join climb c on c.segment_id = s.id " &
      "where s.id in (select value from json_each(:ids)) order by c.gain_m desc, s.id",
    ids = jsonList(ids),
  ):
    let name = names.getOrDefault(id, unnamed)
    if result.len == 0:
      result.add name
    result.add fmt"{name} ({km(lengthM)}, {gainText(gainM)})"

proc oneClimb(st: Session, text: string): int64 {.nimcall, raises: [StoreError].} =
  ## The one climb the text means: `selected`, the climbs selection's (which must be one); else the climbs whose name
  ## holds the text, as `--names` finds them (`climbsNamed`, retired ones too), of which a name that is the whole text is
  ## the one ("farellones 2" is Farellones₂).  An error if it means none, or several (which, to choose from).
  if text.toLowerAscii == "selected":
    let chosen = chosenClimbs(st)
    if chosen.len != 1:
      raiseStore(
        fmt"`selected` is the climb of the climbs selection, which must hold one, and it holds {chosen.len} (see `nch climbs`)"
      )
    return chosen[0]
  let ids = climbsNamed(st, @[text], retiredToo = true)[0].ids
  if ids.len == 0:
    raiseStore(noClimbNamed(text, retiredToo = true))
  if ids.len == 1:
    return ids[0]
  let wanted = ordinalForms(text).mapIt(foldText(it))
  let names = shownNames(st)
  let whole = ids.filterIt(foldText(names.getOrDefault(it, "")) in wanted)
  if whole.len == 1:
    return whole[0]
  let c = candidates(st, ids)
  let example = c[0]
  raiseStore(
    fmt"'{text}' is in the names of {ids.len} climbs; give one (its number may be typed as a digit: `{typedForm(example)}` for {example}): " &
      c[1 .. ^1].join(", ")
  )

func effortsOf(climb: int64, slot: string): Sql =
  sqlOf("effort e where e.activity_id = a.id and e.segment_id = :" & slot).with(
    slot, climb
  )

func climbTimeValue(): Value =
  Value(
    subject: "activities",
    name: "climb-time",
    quantity: quExactDuration,
    descending: false,
    help: ~"the time up a climb, gate to gate",
    first: ~"the fastest up the climb first: `climb-time:CLIMB`",
    total: toNone,
    shown: false,
    sql: sqlOf("e.elapsed_s"),
    item: some(
      ItemOf(
        metavar: "CLIMB",
        help: ~"one climb: its name as `nch climbs` shows it, or part of it, with its number typed as a digit if you like (`farellones₂`, `farellones2` or \"farellones 2\"), or `selected`, the climb of the climbs selection.  A ride is found if any of its times up it is in the range (a ride that went up twice has two, which its column shows, the oldest first)",
        completion: completesFrom(completeClimbWords),
        find: oneClimb,
        rows: effortsOf,
        at: sqlOf("e.start_epoch"),
      )
    ),
    needs: @["climb-names"], # (the efforts, and the names a climb is found by)
  )

proc contribution*(): Contribution =
  ## The value `climb-time`.
  contribute(valuePoint, climbTimeValue())

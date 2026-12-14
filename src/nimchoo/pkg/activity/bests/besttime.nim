## A ride's best time over a target, as a value of the activities of one item, the target (`subject/values`): `nch
## activities --best-time 50km ..1h40m` (the rides whose best 50 km took under 1h40m), `--sort best-time:+1000m` (the
## fastest first: the ranking over the target), and a column of each ride's best.  A ride that does not reach the target
## has none.

import std/[options, sequtils, strformat, strutils, tables]
import ../../../core/[errors, extension, markup, optdoc]
import ../../library/lookup/lookup
import ../../resource/db/sqltext
import ../../spine/user/session
import ../../registry/subject/values
import ./targets

{.push raises: [].}

func labels(): seq[string] =
  Target.toSeq.mapIt(it.label)

proc oneTarget(st: Session, text: string): int64 {.nimcall, raises: [StoreError].} =
  ## The target the text names (as shown, case ignored: "10km", "+500m"); an error that lists them if it names none.
  let typed = text.toLowerAscii
  if typed notin targetLabelled:
    raiseStore(fmt"'{text}' is not a target; the targets are " & labels().join(", "))
  int64(ord(targetLabelled.must(typed)))

func bestOf(target: int64, slot: string): Sql =
  sqlOf("best b where b.activity_id = a.id and b.target = :" & slot).with(
    slot, Target(target).label
  )

func bestTimeValue(): Value =
  Value(
    subject: "activities",
    name: "best-time",
    quantity: quExactDuration,
    descending: false,
    help: ~"the ride's best time over a distance or a height climbed, stops included (see `nch summary`)",
    first: ~"the fastest over the target first: `best-time:TARGET`",
    total: toNone,
    shown: false,
    sql: sqlOf("b.elapsed_s"),
    item: some(
      ItemOf(
        metavar: "TARGET",
        help: ~"one target: a distance ({labels()[0]}, ...) or a height climbed (+500m, ...), as `nch summary` shows it",
        completion: Completion(kind: ckWords, words: labels()),
        find: oneTarget,
        rows: bestOf,
        at: sqlOf("b.start_epoch"),
      )
    ),
    needs: @["bests"],
  )

proc contribution*(): Contribution =
  ## The value `best-time`.
  contribute(valuePoint, bestTimeValue())

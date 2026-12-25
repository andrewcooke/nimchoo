## A ride's best time over a target, as a value of the activities of one item, the target (`subject/values`): `nch
## activities --best-time 50km ..1h40m` (the rides whose best 50 km took under 1h40m), `--sort best-time:+640m` (the
## fastest first: the ranking over the target), and a column of each ride's best.  A ride that does not reach the target
## has none.

import std/[options, sequtils, strformat, strutils]
import ../../../core/[errors, extension, markup, optdoc]
import ../../resource/db/sqltext
import ../../spine/user/session
import ../../registry/subject/values
import ./targets

{.push raises: [].}

func labels(): seq[string] =
  Target.toSeq.mapIt(it.label)

proc oneTarget(st: Session, text: string): int64 {.nimcall, raises: [StoreError].} =
  ## The target the text names (as shown, case ignored: "10km", "+160m"); an error that lists them if it names none.
  let target = targetNamed(text)
  if target.isNone:
    raiseStore(fmt"'{text}' is not a target; the targets are " & labels().join(", "))
  int64(ord(target.get))

func bestOf(target: int64, slot: string): Sql =
  sqlOf("best b where b.activity_id = a.id and b.target = :" & slot).with(slot, target)

func bestTimeValue(): Value =
  Value(
    subject: "activities",
    name: "best-time",
    tables: @["activity", "best"],
    quantity: quExactDuration,
    descending: false,
    help: ~"the ride's best time over a distance, or up a climb of a category, stops included (as `nch` shows it)",
    first: ~"the fastest over the target first: `best-time:TARGET`",
    total: toNone,
    shown: false,
    sql: sqlOf("b.elapsed_s"),
    item: some(
      ItemOf(
        metavar: "TARGET",
        help: ~"one target: a distance ({labels()[0]}, ...) or the gain of a category of climb (+80m, ...: `nch` shows which)",
        completion: Completion(kind: ckWords, words: labels()),
        find: oneTarget,
        rows: bestOf,
        at: sqlOf("b.start_epoch"),
      )
    ),
  )

proc contribution*(): Contribution =
  ## The value `best-time`.
  contribute(valuePoint, bestTimeValue())

## An activity's riding and its breaks as the database holds them (`activity`, `ride_break`; see `ride/stretch.nim`): the
## stretches of riding are the riding cut at its breaks.  Whoever analyses a ride's positions as a line (climbs, efforts)
## reads them by stretch (`series/stored.readTrack`), and so cannot join the two sides of a break.

import std/[options, strutils]
import ../../../core/[errors, ids]
import ../../library/ride/stretch
import ../../library/time/time
import ../../resource/db/[statement, store]

{.push raises: [].}

const
  ridingSql* =
    "select riding_start_epoch, riding_end_epoch from activity where id = :activityId"
  breaksSql* =
    "select start_epoch, end_epoch, kind from ride_break where activity_id = :activityId order by start_epoch"

proc readBreaks*(
    db: DbConn, id: ActivityId
): tuple[riding: Span, breaks: seq[Break]] {.raises: [StoreError].} =
  ## The riding of an activity and its breaks, in time order.  A StoreError for no such activity or a kind not known.
  let riding = db.queryOne(tuple[startT, endT: int64], ridingSql, activityId = id)
  if riding.isNone:
    raiseStore("there is no activity " & $int64(id))
  result.riding =
    Span(startT: UnixTime(riding.get.startT), endT: UnixTime(riding.get.endT))
  for (s, e, kind) in db.query(
    tuple[s, e: int64, kind: string], breaksSql, activityId = id
  ):
    var k: BreakKind
    try:
      k = parseEnum[BreakKind](kind)
    except ValueError:
      raiseStore(
        "a break of activity " & $int64(id) & " is of no known kind: '" & kind & "'"
      )
    result.breaks.add Break(startT: UnixTime(s), endT: UnixTime(e), kind: k)

proc readStretches*(db: DbConn, id: ActivityId): seq[Span] {.raises: [StoreError].} =
  ## The stretches of riding of an activity, in time order (`ride/stretch.nim`).
  let (riding, breaks) = readBreaks(db, id)
  stretchesOf(riding, breaks)

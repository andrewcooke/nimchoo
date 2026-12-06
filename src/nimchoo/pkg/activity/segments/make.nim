## Making segments and their efforts, and deleting segments: the writes of the work that finds them (`climbs/work`), here
## because the tables are this package's.  The statements are prepared once and bound by position: they run for every
## ride.

import ../../../core/[errors, ids]
import ../../resource/db/[sqltext, statement, store]
import ./[match, ordinal]

{.push raises: [].}

type Maker* = object ## the statements that make segments and efforts, prepared
  segment: Stmt
  effort: Stmt

proc maker*(st: Store): Maker {.raises: [StoreError].} =
  ## The statements, prepared on the store's connection (for the length of a transaction of the caller's).
  Maker(
    segment: prepareStmt(
      st.db,
      "insert into segment(length_m, found_epoch, route) values (?, ?, GeomFromText(?, 4326))",
    ),
    effort: prepareStmt(
      st.db,
      "insert or ignore into effort(segment_id, activity_id, start_epoch, " &
        "finish_epoch, elapsed_s, start_m) values (?, ?, ?, ?, ?, ?)",
    ),
  )

proc addSegment*(
    m: Maker, st: Store, lengthM: float, foundAt: int64, route: Path
): int64 {.raises: [StoreError].} =
  ## A new segment (with no name yet, numbered among the unnamed): its id.  Its kind is for the caller to add (a row in
  ## its own table, in the same transaction).
  m.segment.bindReal(1, lengthM)
  m.segment.bindInt(2, foundAt)
  m.segment.bindText(3, lineStringText(route))
  m.segment.run()
  result = lastInsertId(st.db)
  assignNumber(st, result)

proc addEfforts*(
    m: Maker, segment: int64, activity: ActivityId, efforts: seq[Effort]
): int {.raises: [StoreError].} =
  ## The passes of the activity over the segment, as efforts (one already there is kept): how many were given.
  for e in efforts:
    m.effort.bindInt(1, segment)
    m.effort.bindInt(2, activity)
    m.effort.bindReal(3, e.startT)
    m.effort.bindReal(4, e.finishT)
    m.effort.bindReal(5, e.elapsed)
    m.effort.bindReal(6, e.startDist)
    m.effort.run()
    inc result

proc deleteSegments*(st: Store, ids: seq[int64]) {.raises: [StoreError].} =
  ## Delete the segments, with their efforts (and what other packages keep of them: a climb, by cascade), and forget the
  ## numbers given to names that no segment left has (`ordinal.forgetUnheld`).
  st.db.execute(
    "delete from segment where id in (select value from json_each(:ids))",
    ids = jsonList(ids),
  )
  forgetUnheld(st)

## Statements that must hold of the data in any nimchoo database.  What the
## schema cannot say (a constraint over two tables, an order, a decision that
## must have been made) is written here as a query that finds the offenders.
## Used by tests/resource/db/test_invariants.nim (small databases, including ones made
## to break them) and by tests/invariants.nim (`nimble invariants`: the
## author's own database, read only).

import std/strutils
import db_connector/db_sqlite
import nimchoo/core/[errors, ids]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/ride/stretch
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/importer/visits
import nimchoo/pkg/spine/series/stored

const stretchKinds = block:
  ## the kinds of break that end a stretch, as an SQL list: `('manual', 'carried', 'error')`
  var names: seq[string]
  for k in stretchBreaks:
    names.add "'" & $k & "'"
  "(" & names.join(", ") & ")"

type Invariant* = object
  name*: string
  offenders*: string
    ## a query that gives one row per offender (first column: what to show)

const allInvariants* = [
  Invariant(
    name: "every effort lies within one stretch of riding of its activity",
    offenders:
      "select e.activity_id || ' sector ' || e.sector_id || ' at ' || e.start_epoch from effort e " &
      "join activity a on a.id = e.activity_id " &
      "where e.start_epoch < a.riding_start_epoch or e.finish_epoch > a.riding_end_epoch " &
      "or exists (select 1 from ride_break b where b.activity_id = e.activity_id and b.kind in " &
      stretchKinds &
      " and b.start_epoch < e.finish_epoch and b.end_epoch > e.start_epoch)",
  ),
  Invariant(
    name: "an effort starts before it finishes, and elapsed is the difference",
    offenders:
      "select activity_id || ' sector ' || sector_id from effort " &
      "where finish_epoch <= start_epoch or abs(elapsed_s - (finish_epoch - start_epoch)) > 0.001",
  ),
  Invariant(
    name:
      "the breaks of an activity have a length, do not overlap, and are of a known kind",
    offenders:
      "select a.activity_id || ' break at ' || a.start_epoch from ride_break a " &
      "where a.end_epoch <= a.start_epoch or a.kind not in ('manual', 'carried', 'pause', 'error') " &
      "or exists (select 1 from ride_break b where b.activity_id = a.activity_id " &
      "and b.start_epoch > a.start_epoch and b.start_epoch < a.end_epoch)",
  ),
  Invariant(
    name: "the breaks lie within the riding, and the riding within the activity",
    offenders:
      "select cast(a.id as text) from activity a " &
      "where a.riding_start_epoch > a.riding_end_epoch " &
      "or a.riding_start_epoch < a.start_epoch or a.riding_end_epoch > a.end_epoch " &
      "or exists (select 1 from ride_break b where b.activity_id = a.id " &
      "and (b.start_epoch < a.riding_start_epoch or b.end_epoch > a.riding_end_epoch))",
  ),
  Invariant(
    name:
      "the readings of an activity start within the activity (that they end in it: `arrayViolations`)",
    offenders:
      "select cast(a.id as text) from activity a where exists (select 1 from series t " &
      "where t.activity_id = a.id and (t.start_epoch < a.start_epoch or t.start_epoch > a.end_epoch))",
  ),
  Invariant(
    name: "an activity has a start point and an end point exactly when it has positions",
    offenders:
      "select cast(a.id as text) from activity a where (a.start_point is null) <> (a.end_point is null) or " &
      "(a.start_point is null) = " &
      "exists (select 1 from series t where t.activity_id = a.id and t.reading = 'position')",
  ),
  Invariant(
    name: "the visits of an activity to cells are in order and disjoint",
    offenders:
      "select a.activity_id || ' at ' || a.in_epoch from route_cell a " &
      "where a.out_epoch < a.in_epoch or exists (select 1 from route_cell b where b.activity_id = a.activity_id " &
      "and b.in_epoch > a.in_epoch and b.in_epoch <= a.out_epoch)",
  ),
  Invariant(
    name: "an activity has visits to cells exactly when it has positions",
    offenders:
      "select cast(a.id as text) from activity a where exists (select 1 from series t " &
      "where t.activity_id = a.id and t.reading = 'position') != exists (select 1 from route_cell r where r.activity_id = a.id)",
  ),
  Invariant(
    name: "every climb with a route has the cells round both its gates",
    offenders:
      "select cast(s.id as text) from sector s where s.route is not null and (" &
      "not exists (select 1 from sector_gate_cell g where g.sector_id = s.id and g.which = 0) or " &
      "not exists (select 1 from sector_gate_cell g where g.sector_id = s.id and g.which = 1))",
  ),
  Invariant(
    name: "an activity with efforts has been matched to the sectors",
    offenders:
      "select distinct cast(e.activity_id as text) from effort e " &
      "where e.activity_id not in (select activity_id from efforts_done)",
  ),
  Invariant(
    name: "every climb has a name decision (a name, or \"\")",
    offenders: "select cast(id as text) from sector where name is null",
  ),
  Invariant(
    name: "every activity with positions has a naming decision",
    offenders:
      "select cast(id as text) from activity where start_place is null and exists " &
      "(select 1 from series t where t.activity_id = activity.id and t.reading = 'position')",
  ),
  Invariant(
    name: "a climb has positive length and gain",
    offenders:
      "select cast(s.id as text) from sector s join climb c on c.sector_id = s.id " &
      "where s.length_m <= 0 or c.gain_m <= 0",
  ),
  Invariant(
    name: "every sector has one kind (now: a climb, a row in climb)",
    offenders:
      "select cast(id as text) from sector where id not in (select sector_id from climb)",
  ),
  Invariant(
    name: "no foreign key points at nothing",
    offenders:
      "select \"table\" || ' row ' || ifnull(rowid, '(no rowid)') from pragma_foreign_key_check",
  ),
]

proc arrayViolations(db: DbConn): seq[string] {.raises: [StoreError].} =
  ## The invariants that need the arrays decoded (SQL cannot read them).
  var badVisits, badHeart, badEnd: seq[string]
  for (id, endT) in db.query(
    (int64, int64),
    "select t.activity_id, a.end_epoch from series t join activity a on a.id = t.activity_id " &
      "where t.reading = 'position' order by 1",
  ):
    let positions = readPositions(db, ActivityId(id))
    if positions.len > 0 and int64(positions[^1].t) > endT:
      badEnd.add $id
    let expected = visitsOf(positions)
    let stored = db.query(
      tuple[cell, tIn, tOut: int64],
      "select cell, in_epoch, out_epoch from route_cell where activity_id = :id order by in_epoch",
      id = id,
    )
    var same = expected.len == stored.len
    if same:
      for i, v in expected:
        same =
          same and int64(v.cell) == stored[i].cell and int64(v.tIn) == stored[i].tIn and
          int64(v.tOut) == stored[i].tOut
    if not same:
      badVisits.add $id
  for id in db.query(
    int64,
    "select activity_id from series where reading = :hr order by activity_id",
    hr = rdHeartRate.name,
  ):
    for (_, bpm) in readSeries(db, ActivityId(id), rdHeartRate):
      if bpm < 1 or bpm > 250:
        badHeart.add $id
        break
  if badVisits.len > 0:
    result.add "the visits of an activity to cells are those of its stored positions: " &
      $badVisits.len & " (" & badVisits[0 ..< min(badVisits.len, 5)].join(", ") & ")"
  if badEnd.len > 0:
    result.add "the positions of an activity end within the activity: " & $badEnd.len &
      " (" & badEnd[0 ..< min(badEnd.len, 5)].join(", ") & ")"
  if badHeart.len > 0:
    result.add "heart rates are plausible (1 to 250 bpm): " & $badHeart.len & " (" &
      badHeart[0 ..< min(badHeart.len, 5)].join(", ") & ")"

proc violations*(db: DbConn): seq[string] =
  ## One line per invariant that does not hold: its name, how many offenders,
  ## and the first few.
  for inv in allInvariants:
    let rows = db.query(string, inv.offenders & " limit 6")
    if rows.len > 0:
      let n = db.scalar(int, "select count(*) from (" & inv.offenders & ")")
      result.add inv.name & ": " & $n & " (" & rows[0 ..< min(rows.len, 5)].join(", ") &
        ")"
  result.add arrayViolations(db)

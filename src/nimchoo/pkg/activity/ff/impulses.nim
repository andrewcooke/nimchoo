## Working out, storing and reading what the impulses give for the activities (calc.nim does the arithmetic): a lump for
## each stretch of riding.
##
## An activity has lumps for each of its user's impulses if it has heart rate and the user has a threshold heart rate.
## They are worked out by the task `impulses` (`kept.nim`), after an import and before a view that reads them:
## `calculateMissing` finds what is lacking.  (A change of the threshold heart rate or the zones deletes the user's
## lumps: see the trigger in 001-schema.sql.)

import std/[math, options, tables, times]
import ../../../core/[errors, line, markup]
import ../../library/readings/[believed, readings]
import ../../library/time/time
import ../../library/ui/units
import ../../resource/db/[sqltext, statement, store]
import ../../spine/importer/riding
import ../../spine/series/stored as series
import ../../spine/user/[profile, session, zones]
import ./[calc, curve, models]

{.push raises: [].}

type Calculated* = object
  activities*, stretches*: int ## activities worked out, lumps written
  faults*: seq[tuple[activity: ActivityId, flat, spikes: int]]
    ## the activities some of whose readings were faults of the sensor, and how many of each kind (`readings/believed`)

proc heartRuns*(
    db: DbConn, activityId: ActivityId
): tuple[runs: Runs, flat, spikes: int] {.raises: [StoreError].} =
  ## An activity's heart rate while it was active, without the faults of the sensor (`readings/believed`), and how many
  ## faults of each kind there were.
  var recorded: seq[(UnixTime, int)]
  for (t, bpm) in readSeries(db, activityId, rdHeartRate):
    recorded.add (t, int(round(bpm)))
  let heart = believedHeart(recorded)
  (runsOf(heart.kept, readBreaks(db, activityId).breaks), heart.flat, heart.spikes)

proc stretchesOf(
    db: DbConn, activityId: ActivityId
): seq[tuple[n: int64, stretch: Stretch]] {.raises: [StoreError].} =
  ## The activity's stretches of riding, in time order, with their numbers (from 0).
  for n, s in readStretches(db, activityId):
    result.add (int64(n), (int64(s.startT), int64(s.endT)))

proc calculateActivity(
    db: DbConn, activityId: ActivityId, h: Heart, i: Impulse
): tuple[stretches, flat, spikes: int] {.raises: [StoreError].} =
  ## Work out and store what an impulse gives for one activity (replacing any), a lump a stretch, from its heart rate
  ## (`heartRuns`); the number of stretches, and of the faults of each kind.
  let stretches = stretchesOf(db, activityId)
  var spans: seq[Stretch]
  for (_, s) in stretches:
    spans.add s
  let heart = heartRuns(db, activityId)
  (result.flat, result.spikes) = (heart.flat, heart.spikes)
  let lumps = stretchImpulse(heart.runs, spans, h, i)
  db.execute(
    "delete from impulse_lump where activity_id = :activityId and impulse_id = :impulseId",
    activityId = activityId,
    impulseId = i.id,
  )
  if lumps.len == 0:
    return
  let st = prepareStmt(
    db,
    "insert into impulse_lump(activity_id, impulse_id, n, centre_epoch, value_per_10s) values (?, ?, ?, ?, ?)",
  )
  for k, (t, v) in lumps:
    st.bindInt(1, activityId)
    st.bindInt(2, i.id)
    st.bindInt(3, stretches[k].n)
    st.bindInt(4, t)
    st.bindReal(5, v)
    st.run()
  result.stretches = lumps.len

proc missing(
    db: DbConn, userId: UserId, impulseId: ImpulseId
): seq[ActivityId] {.raises: [StoreError].} =
  ## The user's activities that have heart rate but no lumps for the impulse.
  db.query(
    ActivityId,
    """select a.id from activity a join file f on f.id = a.file_id
        where f.user_id = :userId
          and exists (select 1 from series h where h.activity_id = a.id and h.reading = :heartRate)
          and not exists (select 1 from impulse_lump l where l.activity_id = a.id and l.impulse_id = :impulseId)
        order by a.id""",
    userId = userId,
    impulseId = impulseId,
    heartRate = rdHeartRate.name,
  )

proc calculateMissing*(
    db: DbConn, userId: UserId, i: Impulse
): Calculated {.raises: [StoreError].} =
  ## Work out the lumps the user's activities lack for an impulse.  Nothing if the user has no
  ## threshold heart rate.  (Every stretch gets a row, of zero if need be, so an activity is worked
  ## out once.)
  let heart = heartOf(db, userId)
  if heart.isNone:
    return
  for id in missing(db, userId, i.id):
    let (n, flat, spikes) = calculateActivity(db, id, heart.get, i)
    result.stretches += n
    if n > 0:
      inc result.activities
    if flat + spikes > 0:
      result.faults.add (id, flat, spikes)

const counted = """impulse_lump l join activity a on a.id = l.activity_id
    where l.impulse_id = (select impulse_id from ff_model where id = :model)
      and not exists (select 1 from ff_model_pattern p where p.model_id = :model
        and not exists (select 1 from tagged t where t.activity_id = a.id and t.tag glob p.pattern))"""
  ## the lumps `l` of the activities `a` that the model counts (those with a tag matching each of its patterns), as what
  ## follows `from`, ending in a `where` that more may follow with `and`

proc lumpsOf*(db: DbConn, m: Model): seq[Lump] {.raises: [StoreError].} =
  ## What the model adds up: the lumps of its impulse over the activities that count, in time order (those of zero left
  ## out: they add nothing).
  db.query(
    Lump,
    "select l.centre_epoch, l.value_per_10s from " & counted &
      " and l.value_per_10s > 0 order by l.centre_epoch",
    model = m.id,
  )

proc rideImpulse*(
    db: DbConn, activity: int64, m: Model
): Option[float] {.raises: [StoreError].} =
  ## What an activity adds to a model; none if it has no heart rate or the model does not count it (its tags).
  db.scalar(
    Option[float],
    "select sum(l.value_per_10s) from " & counted & " and a.id = :activity",
    activity = activity,
    model = m.id,
  )

func rideImpulseSql*(user, activity: string): string =
  ## The impulse of an activity, by the first selected of the user's impulses (null if it has none, or none is
  ## selected): the one way a ride's impulse is read, so that the listing, the calendar and the summary agree.  (The
  ## user and the activity are SQL expressions.)
  "(select sum(l.value_per_10s) from impulse_lump l where l.activity_id = " & activity &
    " and l.impulse_id = (select t.id from impulse t where t.user_id = " & user &
    " and t.selected" & byName & " limit 1))"

func faultsLine*(flat, spikes: int): Line =
  ## The faults of the sensor ignored in a ride's heart rate: "11,179 heart-rate readings that do not change and 3
  ## spikes ignored: a fault of the sensor?" (each part only if there are some).
  if flat > 0:
    result.add ~"{count(flat)} heart-rate readings that do not change"
    if spikes > 0:
      let n = counted(spikes, "spike", "spikes")
      result.add ~" and {n}"
  else:
    let n = counted(spikes, "heart-rate spike", "heart-rate spikes")
    result.add ~"{n}"
  result.add ~" ignored: a fault of the sensor?"

proc faultLines(
    db: DbConn, faults: OrderedTable[ActivityId, (int, int)]
): seq[Line] {.raises: [StoreError].} =
  ## What to say of the activities whose heart rate had faults of the sensor: when each started, and what was ignored.
  for id, (flat, spikes) in faults:
    let t = db.scalar(int64, "select start_epoch from activity where id = :id", id = id)
    result.add ~"{dateTimeText(UnixTime(t), local())}: " & faultsLine(flat, spikes)

const
  impulseTables* = @[
    "activity", "file", "series", "impulse", "impulse_lump", "ride_break",
    "user_profile", "user_zone",
  ]
    ## what is read to show impulses (what is lacking is worked out first, by the task `impulses`): the tables of a
    ## shade
  modelTables* =
    impulseTables &
    @["ff_model", "ff_model_pattern", "tagged"]
      ## what is read to show the curves of models

proc ensureImpulses*(st: Session): seq[Line] {.raises: [StoreError].} =
  ## Work out the lumps the user's activities lack for each of the user's impulses, in one transaction; what to say of
  ## the faults of the sensor in their heart rates (once an activity, whatever the impulses: when they are worked out).
  var faults: OrderedTable[ActivityId, (int, int)]
  st.writing:
    for i in load(st.db, st.userId, Impulse):
      for (id, flat, spikes) in calculateMissing(st.db, st.userId, i).faults:
        faults[id] = (flat, spikes)
  faultLines(st.db, faults)

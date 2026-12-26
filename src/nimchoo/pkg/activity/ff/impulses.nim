## Working out and storing the impulses of activities (calc.nim does the arithmetic).
##
## An activity has impulses for a model if it has heart rate and its user has a threshold heart rate.  They are worked
## out by the task `impulses` (`kept.nim`), after an import and before a view that reads them: `calculateMissing` finds
## what is lacking.  (A change of the threshold heart rate or the zones deletes the user's impulses: see the trigger in
## 001-schema.sql.)

import std/[math, options, strformat, tables, times]
import ../../../core/[errors, line, markup]
import ../../library/readings/[believed, readings]
import ../../library/time/time
import ../../library/ui/units
import ../../resource/db/[statement, store]
import ../../spine/importer/riding
import ../../spine/series/stored as series
import ../../spine/user/[profile, session, zones]
import ./[calc, models]

{.push raises: [].}

type Calculated* = object
  activities*, stretches*: int ## activities worked out, impulse rows written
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
    db: DbConn, activityId: ActivityId, h: Heart, m: Model
): tuple[stretches, flat, spikes: int] {.raises: [StoreError].} =
  ## Work out and store one activity's impulses for a model (replacing any), one a stretch, from its heart rate
  ## (`heartRuns`); the number of stretches, and of the faults of each kind.
  let stretches = stretchesOf(db, activityId)
  var spans: seq[Stretch]
  for (_, s) in stretches:
    spans.add s
  let heart = heartRuns(db, activityId)
  (result.flat, result.spikes) = (heart.flat, heart.spikes)
  let lumps = stretchImpulse(heart.runs, spans, h, m)
  db.execute(
    "delete from impulse where activity_id = :activityId and model_id = :modelId",
    activityId = activityId,
    modelId = m.id,
  )
  if lumps.len == 0:
    return
  let st = prepareStmt(
    db,
    "insert into impulse(activity_id, model_id, n, centre_epoch, value_per_10s) values (?, ?, ?, ?, ?)",
  )
  for k, (t, v) in lumps:
    st.bindInt(1, activityId)
    st.bindInt(2, m.id)
    st.bindInt(3, stretches[k].n)
    st.bindInt(4, t)
    st.bindReal(5, v)
    st.run()
  result.stretches = lumps.len

proc missing(
    db: DbConn, userId: UserId, modelId: ModelId
): seq[ActivityId] {.raises: [StoreError].} =
  ## The user's activities that have heart rate but no impulses for the model.
  db.query(
    ActivityId,
    """select a.id from activity a join file f on f.id = a.file_id
        where f.user_id = :userId
          and exists (select 1 from series h where h.activity_id = a.id and h.reading = :heartRate)
          and not exists (select 1 from impulse i where i.activity_id = a.id and i.model_id = :modelId)
        order by a.id""",
    userId = userId,
    modelId = modelId,
    heartRate = rdHeartRate.name,
  )

proc calculateMissing*(
    db: DbConn, userId: UserId, m: Model
): Calculated {.raises: [StoreError].} =
  ## Work out the impulses the user's activities lack for a model.  Nothing if the user has no
  ## threshold heart rate.  (Every stretch gets a row, of zero if need be, so an activity is worked
  ## out once.)  Called when impulses are wanted, by the commands that show them.
  let heart = heartOf(db, userId)
  if heart.isNone:
    return
  for id in missing(db, userId, m.id):
    let (n, flat, spikes) = calculateActivity(db, id, heart.get, m)
    result.stretches += n
    if n > 0:
      inc result.activities
    if flat + spikes > 0:
      result.faults.add (id, flat, spikes)

func countsSql(model, activity: string): string =
  ## Whether the model (an SQL expression) counts the activity `activity` (an alias): it has a tag matching each of the
  ## model's patterns.
  "not exists (select 1 from ff_model_pattern p where p.model_id = " & model &
    " and not exists (select 1 from tagged t where t.activity_id = " & activity &
    ".id and t.tag glob p.pattern))"

func countedSql*(model: string): string =
  ## The impulses `i` in the model `model` (an SQL expression) of the activities it counts (those with a tag matching
  ## each of its patterns), each with its activity `ia`, as what follows `from`, ending in a `where` that more may
  ## follow with `and`.  The one way a ride's impulse is read, so that the listing, the plot, the calendar and the
  ## summary agree.
  "impulse i join activity ia on ia.id = i.activity_id where i.model_id = " & model &
    " and " & countsSql(model, "ia")

proc userLumps*(
    db: DbConn, userId: UserId, m: Model
): seq[Lump] {.raises: [StoreError].} =
  ## The user's impulses for a model, over the activities that count in it (those with a tag matching each of its
  ## patterns), in time order (those of zero left out: they add nothing).
  db.query(
    Lump,
    "select i.centre_epoch, i.value_per_10s from " & countedSql(":modelId") &
      """ and i.value_per_10s > 0
        and ia.file_id in (select id from file where user_id = :userId) order by i.centre_epoch""",
    userId = userId,
    modelId = m.id,
  )

proc rideImpulse*(
    db: DbConn, activity: int64, m: Model
): Option[float] {.raises: [StoreError].} =
  ## An activity's impulse in a model: the sum of its lumps; none if it has none (no heart rate) or the model does not
  ## count it (its tags).
  db.scalar(
    Option[float],
    "select sum(i.value_per_10s) from " & countedSql(":modelId") &
      " and ia.id = :activity",
    activity = activity,
    modelId = m.id,
  )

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
    let day = fromUnix(t).local.format("yyyy-MM-dd HH:mm")
    result.add ~"{day}: " & faultsLine(flat, spikes)

const impulseTables* = @[
  "activity", "ff_model", "ff_model_pattern", "file", "series", "tagged", "impulse",
  "model_selection", "ride_break", "user_profile", "user_zone",
]
  ## what is read to show impulses (those lacking are worked out first, by the task `impulses`): the tables of a frame
  ## or a shade

proc ensureImpulses*(st: Session, ms: seq[Model]): seq[Line] {.raises: [StoreError].} =
  ## Work out the impulses the user's activities lack for the models, in one transaction; what to say of the faults of
  ## the sensor in their heart rates (once an activity, whatever the models: when its impulses are worked out).  A user
  ## with no FTHR is the one error: the impulses need it.
  let fthr = fthrOf(st.db, st.userId)
  if fthr.isNone:
    raiseStore(
      fmt"{st.userName} has no FTHR, which the impulses need (set it with `nch users --edit {st.userName} --fthr BPM`)"
    )
  var faults: OrderedTable[ActivityId, (int, int)]
  st.writing:
    for m in ms:
      for (id, flat, spikes) in calculateMissing(st.db, st.userId, m).faults:
        faults[id] = (flat, spikes)
  faultLines(st.db, faults)

func noModel*(what: string): Line =
  ## The warning when no model is selected: there is no `what` (impulse, fitness ...) to show.
  ~"no model is selected, so there is no {what} to show (see `nch ff --select`)"

proc firstModel*(
    st: Session, what: string
): tuple[model: Option[Model], warnings: seq[Line]] {.raises: [StoreError].} =
  ## The first of the user's selected models; none, and `noModel(what)`, if no model is selected (the frames and shades
  ## that show one model).
  let ms = selectedModels(st.db, st.userId)
  if ms.len == 0:
    return (none(Model), @[noModel(what)])
  (some(ms[0]), @[])

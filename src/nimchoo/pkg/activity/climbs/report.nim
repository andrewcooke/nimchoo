## What `nch climbs` shows: the rows (from the tables, after `ensureClimbs`) and the lines made from
## them.  Distances are metres in the database and kilometres on the screen; a time is gate to
## gate, stops included.  The formatting is pure.

import std/[options, sequtils, strformat, tables]
import ../../../core/[columns, errors, markup]
import ../../library/fold/fold
import ../../library/ui/[style, units]
import ../../resource/db/[sqltext, statement, store]
import ../../registry/subject/values
import ../segments/[display, shown]
import ./[describe, work]

{.push raises: [].}

# --- the rows

type NamedClimbs* = tuple[text: string, ids: seq[int64]]
  ## the climbs a text typed by the user meant (none: no climb has it)

proc climbsNamed*(
    st: Store, texts: seq[string], retiredToo: bool
): seq[NamedClimbs] {.raises: [StoreError].} =
  ## Match typed texts to climbs: the one rule for `climbs --names` and `activities --climbs`.  A climb's name as shown
  ## ("Farellones₂") holds the text, case and accents ignored ("farellones 2" and "farellones2" mean "farellones₂":
  ## `ordinalForms`), a number the text ends in being a whole number (`holdsTyped`).  Retired climbs only with `retiredToo`.
  ## The ids of each text are the biggest climb first.
  let names = shownNames(st)
  let ids = st.db.query(
    int64,
    "select s.id from segment s join climb c on c.segment_id = s.id where " &
      (if retiredToo: "1" else: "s.retired = 0") & " order by c.gain_m desc, s.id",
  )
  for t in texts:
    let wanted = ordinalForms(t).mapIt(foldText(it))
    var hits: seq[int64]
    for id in ids:
      let shown = foldText(names.getOrDefault(id, ""))
      if wanted.anyIt(holdsTyped(shown, it)):
        hits.add id
    result.add (t, hits)

func noClimbNamed*(text: string, retiredToo: bool): string =
  ## The error when no climb matches a text (`climbsNamed`).
  let which = if retiredToo: "no climb" else: "no climb that is not retired"
  fmt"{which} has '{text}' in its name (`nch climbs --all` lists them)"

proc countRetired*(st: Store): int {.raises: [StoreError].} =
  ## How many climbs are retired (hidden).
  st.db.scalar(
    int,
    "select count(*) from segment s join climb c on c.segment_id = s.id where s.retired = 1",
  )

proc countLive*(st: Store): int {.raises: [StoreError].} =
  ## How many climbs are not retired (those a list is chosen from).
  st.db.scalar(
    int,
    "select count(*) from segment s join climb c on c.segment_id = s.id where s.retired = 0",
  )

# --- the lines

const nameWidth = 30

func cut*(name: string, width = nameWidth): string =
  ## A name no wider than `width` columns (`columns`: a Chinese name is cut sooner); a longer one ends in "...", but a
  ## trailing subscript number is kept.
  if name.columns <= width:
    return name
  var base = name
  var suffix = ""
  if endsWithSubscript(name):
    base = withoutSubscript(name)
    suffix = name[base.len .. ^1]
  let room = width - suffix.columns
  if room < 4 or base.columns <= room:
    fmt"{name.firstColumns(width - 3)}..."
  else:
    fmt"{base.firstColumns(room - 3)}...{suffix}"

func climbOf*(
    name: string, category: Option[string], lengthM, gainM, gradient: float
): ClimbInfo =
  ## The description of a climb (see ClimbInfo) from its columns.
  ClimbInfo(
    name: cut(name),
    category: category,
    lengthM: lengthM,
    gainM: gainM,
    gradient: gradient,
  )

# --- the display while the climbs are worked out

func climbingLines*(done, total: int, worked: Worked): seq[Line] =
  ## The two lines that follow the work, as the import's do: the first plain ("climbing" emphasised), the second
  ## the counts good, joined by hidden dots.  The last frame is left on the screen.
  ##
  ##     climbing 120 / 1,986 activities
  ##     climbs 12 · efforts 40
  let (d, t) = (count(done), count(total))
  let (c, e) = (count(worked.segments), count(worked.efforts))
  @[
    ~"<em climbing {d}> / {t} activities",
    ~"<good climbs {c}><hide  · ><good efforts {e}>",
  ]

func workedText*(worked: Worked): string =
  ## What was worked out, in words: "1,986 activities: 161 new climbs, 3,635 efforts".
  let activities = counted(worked.activities, "activity", "activities")
  let climbs = counted(worked.segments, "new climb", "new climbs")
  fmt"{activities}: {climbs}, {counted(worked.efforts, ""effort"", ""efforts"")}"

proc totalsText*(
    st: Store, values: seq[Value], ids: seq[int64]
): string {.raises: [StoreError].} =
  ## "; efforts 1,234": the total of each value that has one (`totalText`), over the climbs `ids`, for the last line.
  var totals: seq[string]
  for v in values:
    let how =
      case v.total
      of toSum: "sum"
      of toMax: "max"
      of toNone: ""
    if how.len == 0 or ids.len == 0:
      continue
    let (x, covered, rows) = st.db.scalar(
      (Option[float], int, int),
      sqlOf("select " & how & "((") & v.sql & sqlOf(")), count((") & v.sql &
        sqlOf(
          ")), count(*) from segment s join climb c on c.segment_id = s.id where s.id in (select value from json_each(:ids))"
        )
        .with("ids", jsonList(ids)),
    )
    if x.isSome:
      totals.add totalText(v, x.get, covered, rows)
  totalsTail(totals)

## What `nch climbs` shows: the rows (from the tables, after `ensureClimbs`) and the lines made from
## them.  Distances are metres in the database and kilometres on the screen; a time is gate to
## gate, stops included.  The formatting is pure.

import std/[options, sequtils, strformat, strutils, tables, unicode]
import ../../../core/[errors, markup, ruled]
import ../../library/fold/fold
import ../../library/ui/[style, units]
import ../../resource/db/[sqltext, statement, store]
import ../../registry/subject/values
import ../segments/[display, shown]
import ./[describe, work]

{.push raises: [].}

type SegmentRow* = object
  id*: int64
  lengthM*, gainM*, gradient*: float
  category*: Option[string]
  name*: string ## as shown: "name₃", "unnamed" if it has none
  efforts*: int
  manual*: bool ## the name was given by a person
  retired*: bool ## hidden from the lists

# --- the rows

type NamedClimbs* = tuple[text: string, ids: seq[int64]]
  ## the climbs a text typed by the user meant (none: no climb has it)

proc climbsNamed*(
    st: Store, texts: seq[string], retiredToo: bool
): seq[NamedClimbs] {.raises: [StoreError].} =
  ## Match typed texts to climbs: the one rule for `climbs --names` and `activities --climbs`.  A climb's name as shown
  ## ("Farellones₂") holds the text, case and accents ignored ("farellones 2" and "farellones2" mean "farellones₂": `ordinalForms`);
  ## a text no name holds that is a whole number is a climb's number (`climbNumber`).  Retired climbs only with `retiredToo`.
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
      if wanted.anyIt(it in shown):
        hits.add id
    if hits.len == 0:
      let n = climbNumber(t)
      if n.isSome and n.get in ids:
        hits.add n.get
    result.add (t, hits)

func noClimbNamed*(text: string, retiredToo: bool): string =
  ## The error when no climb matches a text (`climbsNamed`).
  let which = if retiredToo: "no climb" else: "no climb that is not retired"
  fmt"{which} has '{text}' in its name or is numbered so (`nch climbs --all` lists them)"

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

proc allSegments*(
    st: Store, retired = false
): seq[SegmentRow] {.raises: [StoreError].} =
  ## The segments that are not retired (or, with `retired`, only those that are), the biggest climb first.  The names are
  ## numbered among all of them, retired ones too.
  let names = shownNames(st)
  for r in st.db.query(
    SegmentRow,
    """select s.id, s.length_m, c.gain_m, c.gradient_pct, c.category, '',
              (select count(*) from effort e where e.segment_id = s.id), s.manual, s.retired
         from segment s join climb c on c.segment_id = s.id where s.retired = :retired order by c.gain_m desc, s.id""",
    retired = retired,
  ):
    var row = r
    row.name = names.getOrDefault(r.id, unnamed)
    result.add row

# --- the lines

const nameWidth = 30

func cut*(name: string, width = nameWidth): string =
  ## A name no wider than `width` characters; a longer one ends in "...", but a trailing subscript number is kept.
  if name.runeLen <= width:
    return name
  var base = name
  var suffix = ""
  if endsWithSubscript(name):
    base = withoutSubscript(name)
    suffix = name[base.len .. ^1]
  let room = width - suffix.runeLen
  if room < 4 or base.runeLen <= room:
    fmt"{name.runeSubStr(0, width - 3)}..."
  else:
    fmt"{base.runeSubStr(0, room - 3)}...{suffix}"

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

func segmentLines*(rows: seq[SegmentRow], room: Room): seq[Line] =
  ## A table of the climbs with a line of headings: each the standard way, then how often it was ridden, and "manual"
  ## against a name given by a person.  Only the climbs: how the rides went is `nch climbs` (and -v).
  var cells: seq[seq[string]]
  for s in rows:
    cells.add climbCells(climbOf(s.name, s.category, s.lengthM, s.gainM, s.gradient)) &
      @[$s.efforts, (if s.manual: "manual" else: "")]
  ruled(climbHeadings & @["efforts", ""], cells, room, right = {2, 3, 4, 5, 6})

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
  ## ", 1,234m": the total of each value that has one (`Value.total`), over the climbs `ids`, for the last line.
  for v in values:
    let how =
      case v.total
      of toSum: "sum"
      of toMax: "max"
      of toNone: ""
    if how.len == 0 or ids.len == 0:
      continue
    let x = st.db.scalar(
      Option[float],
      sqlOf("select " & how & "((") & v.sql &
        sqlOf(
          ")) from segment s join climb c on c.segment_id = s.id where s.id in (select value from json_each(:ids))"
        )
        .with("ids", jsonList(ids)),
    )
    if x.isSome:
      result.add ", " & total(v.quantity, x.get)

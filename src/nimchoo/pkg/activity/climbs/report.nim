## How a climb is put into words: its description from its columns (the name cut to fit), and the lines that follow
## the work while the climbs are worked out.  Pure.

import std/[options, strformat]
import ../../../core/[columns, markup]
import ../../library/ui/[style, units]
import ../sectors/display
import ./[describe, work]

{.push raises: [].}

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
  let (c, e) = (count(worked.sectors), count(worked.efforts))
  @[
    ~"<em climbing {d}> / {t} activities",
    ~"<good climbs {c}><hide  · ><good efforts {e}>",
  ]

func workedLine*(worked: Worked): Line =
  ## What was worked out: "found 161 new climbs and 3,635 efforts in 1,986 activities", what was made in `good`.
  let activities = counted(worked.activities, "activity", "activities")
  let climbs = counted(worked.sectors, "new climb", "new climbs")
  let efforts = counted(worked.efforts, "effort", "efforts")
  ~"found <good {climbs}> and <good {efforts}> in {activities}"

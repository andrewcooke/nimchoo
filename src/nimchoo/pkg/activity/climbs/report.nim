## How a climb is put into words: its description from its columns (the name cut to fit), and the lines that follow
## the work while the climbs are worked out.  Pure.

import std/[options, strformat]
import ../../../core/columns
import ../../library/ui/vocabulary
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

func climbingProgress*(n, total: int, worked: Worked): Progress =
  ## "finding climbs in 120/1,986 activities · climbs 12 · efforts 40" (`progressLine`).
  progress(
    "finding climbs in",
    "found climbs in",
    n,
    total,
    "activity",
    "activities",
    @[tally("climbs", worked.sectors), tally("efforts", worked.efforts)],
  )

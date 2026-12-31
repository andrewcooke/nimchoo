## A sector's attempts as a section of its summary (`summary/sections`; a climb's), the same for every kind.
## Each sector is titled as its kind describes it (`kinds.describe`); its section is the user's attempts on it, ranked
## (`activities/rankedrides`, the same places as the efforts of a ride: `summarysection.nim`), each with its speed over
## the length of the sector, so that the faster always has the greater.

import std/[options, sequtils, tables, times]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/lookup/lookup
import ../../library/ui/[quantity, units, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../activities/rankedrides
import ../ranks/[places, ranks]
import ../../view/summary/[blocks, sections]
import ./[kinds, ranks]

{.push raises: [].}

proc readAttempts(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  ## The user's attempts on the sector `id`, the fastest first: the headline (how many, and their medals), then a row
  ## each.  None: the user has not ridden it.
  let length =
    st.db.scalar(float, "select length_m from sector where id = :id", id = id)
  func shown(elapsed: float): Line =
    timeOver(length, elapsed)

  rankedSection(st, effortTimes, id, "efforts", shown)

func attemptSection*(k: SectorKind): SummarySection =
  ## The attempts on a sector of the kind, offered to the summary of the kind's subject (named as the kind is).
  SummarySection(
    subject: k.name,
    name: "efforts",
    tables: @["activity", "activity_selection", "file", "tagged", "effort", "sector"],
    summary: ~"your efforts on the {k.one}, the fastest first, with their places and medals (those of the selected rides in colour)",
    read: readAttempts,
  )

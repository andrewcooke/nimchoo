## The profile of a sector, as a section of the summary of its kind's subject (`summary/sections`), above the efforts on
## it: there is no profile of the road itself, only those of the rides over it, so it is that of the effort the cursor
## is on (`effortpicture.nim`), which the window keeps in sight over their table.  Nothing with no heights of the ground
## (yet: `altitude/fill`) for any ride.

import std/[algorithm, options, sequtils, tables]
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/ui/laidout
import ../../resource/db/statement
import ../../spine/series/stored
import ../../spine/user/session
import ../altitude/[blend, drawing, profile]
import ../../view/summary/[blocks, sections]
import ./[effortpicture, kinds, ranks]

{.push raises: [].}

const gradientLengthM = 100.0
  ## the stretches the gradients in the heading are of (over shorter ones, an error of a few metres in the heights is
  ## many per cent)

proc passesOn(st: Session, id: int64): seq[Pass] {.raises: [StoreError].} =
  ## The user's efforts on the sector whose rides have heights, the fastest first (of equal ones, the earlier).
  var profiles: Table[ActivityId, seq[Profile]] # (a ride may have several)
  for a in attemptsOn(st, @[id]).getOrDefault(id).sortedByIt((it.elapsed, it.at)):
    if a.activityId notin profiles:
      profiles[a.activityId] =
        rideProfiles(st.db, a.activityId, readTrack(st.db, a.activityId)).get(@[])
    let pass = profiles.getOrDefault(a.activityId).passIn(int64(a.activityId), a.extent)
    if pass.isSome:
      result.add pass.get

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  let passes = passesOn(st, id)
  if passes.len == 0:
    return @[]
  let heights = passes.frameOf.heights
  let length =
    st.db.scalar(float, "select length_m from sector where id = :id", id = id)
  let draw = proc(columns, rows: int, source: Option[Thing]): Picture =
    var reference = 0
    if source.isSome and source.get.subject == "activities":
      reference = max(0, passes.mapIt(it.ride).find(source.get.id))
        # (the fastest of that ride)
    effortPicture(passes, reference, columns, rows)
  @[
    headline(
      "profile",
      profileFigures(
        heights, length, passes[0].elev.gradientsOver(stepM, gradientLengthM)
      ),
    ),
    blocks.drawing(draw),
  ]

func sectorProfileSection*(k: SectorKind): SummarySection =
  ## The profile of a sector of the kind, offered to the summary of the kind's subject.
  SummarySection(
    subject: k.name,
    name: "profile",
    tables: @[
      "activity", "activity_selection", "file", "tagged", "effort", "ride_break",
      "sector", "series", "terrain",
    ],
    summary: ~"the profile of the {k.one} as you rode it in the effort the cursor is on",
    read: read,
  )

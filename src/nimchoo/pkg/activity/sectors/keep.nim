## The lines of the script of settings (`db/given`) about the sectors of a kind: each says which by where it starts and
## finishes (`--ends`), as names change with the rides and the landmarks.  A sector whose ends moved a little since (it was
## worked out another way) is still the one its line finds (`found.withEnds`), so a line is known by the sector, not
## by its text.

import std/[options, strformat]
import ../../../core/[errors, globals]
import ../../library/geo/position
import ../../resource/db/[given, statement]
import ../../spine/user/session
import ./[found, kinds]

{.push raises: [].}

const
  endsAt = 1 ## where `--ends` is in a line (after the kind)
  actionAt = 4 ## where the action is, after the two positions

func precise(lon, lat: float): string =
  ## A position to about 10 cm.
  fmt"{lat:.6f},{lon:.6f}"

proc endsWords*(st: Session, id: int64): Setting {.raises: [StoreError].} =
  ## Where the sector starts and finishes, as `--ends` takes it.
  let e = st.db.queryOne(
    tuple[startLon, startLat, finishLon, finishLat: float],
    """select ST_X(StartPoint(route)), ST_Y(StartPoint(route)), ST_X(EndPoint(route)), ST_Y(EndPoint(route))
      from sector where id = :id and route is not null""",
    id = id,
  )
  if e.isSome:
    result = @[
      precise(e.get.startLon, e.get.startLat), precise(e.get.finishLon, e.get.finishLat)
    ]

proc forgetSector*(
    g: Globals, st: Session, k: SectorKind, id: int64, action: string
) {.raises: [StoreError].} =
  ## The line that does the action to the sector goes.
  var failed = none(string)
  proc each(words: Setting): Setting =
    result = words
    if words.len > actionAt and words[0] == k.name and words[endsAt] == "--ends" and
        words[actionAt] == action:
      let (a, b) = (parsePosition(words[2]), parsePosition(words[3]))
      if a.isSome and b.isSome:
        try:
          if withEnds(st, k, (start: a.get, finish: b.get)) == some(id):
            return @[]
        except StoreError as e:
          failed = some(e.msg)

  g.reword(st.path, each)
  if failed.isSome:
    raiseStore(failed.get)

proc keepSector*(
    g: Globals,
    st: Session,
    k: SectorKind,
    id: int64,
    action: string,
    values: Setting = @[],
) {.raises: [StoreError].} =
  ## The line that does the action to the sector, with these values.
  g.forgetSector(st, k, id, action)
  let ends = endsWords(st, id)
  if ends.len > 0:
    g.keep(st.path, @[k.name, "--ends"] & ends & action, values)

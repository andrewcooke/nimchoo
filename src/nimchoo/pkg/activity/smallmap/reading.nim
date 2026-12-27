## What a small map shows besides its route, read from the database: the user's rides through it, and the places in it.

import std/[options, sequtils, tables]
import ../../../core/[errors, ids]
import ../../library/ui/laidout
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../../reference/names/[naming, places]
import ./drawing

{.push raises: [].}

proc namesIn*(st: Session, a: Area): seq[Name] {.raises: [StoreError].} =
  ## The places to name on the map, the biggest first.
  townsIn(st, a.box).mapIt(Name(name: it.name, at: (it.lon, it.lat)))

proc ridesIn*(
    st: Session, a: Area, behind: Behind
): OrderedTable[ActivityId, seq[Way]] {.raises: [StoreError].} =
  ## The user's rides that went through the map, of those `behind` it (every one, if it does not say): the stretches of
  ## each.
  let b = a.box
  for id in st.db.query(
    ActivityId,
    "select a.id from activity a join file f on f.id = a.file_id where f.user_id = :userId and " &
      "(:every or a.id in (select value from json_each(:ids))) and " &
      inBox("a.id", "route", "geom", cornerMarks),
    userId = st.userId,
    every = behind.isNone,
    ids = jsonList(behind.get(@[])),
    west = b.minX,
    south = b.minY,
    east = b.maxX,
    north = b.maxY,
  ):
    result[id] = routeOf(st, id).mapIt(
        block:
          let (lons, lats) = it
          toSeq(0 .. lons.high).mapIt((lon: lons[it], lat: lats[it]))
      )

## What a small map shows besides its route, read from the database: the user's rides through it, where they
## live, and the places in it.

import std/sequtils
import ../../../core/[errors, ids]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../../reference/names/[naming, places]
import ./drawing

{.push raises: [].}

proc namesIn*(st: Session, a: Area): seq[Name] {.raises: [StoreError].} =
  ## The places to name on the map, the biggest first.
  townsIn(st, a.box).mapIt(Name(name: it.name, at: (it.lon, it.lat)))

proc homesFor*(st: Session): seq[Point] {.raises: [StoreError].} =
  ## Where the user rides from and back to.
  let rides = st.db.query(
    tuple[startLon, startLat, endLon, endLat: float],
    """select X(a.start_point), Y(a.start_point), X(a.end_point), Y(a.end_point)
         from activity a join file f on f.id = a.file_id
        where f.user_id = :userId and a.start_point is not null order by a.start_epoch, a.id""",
    userId = st.userId,
  )
  homesOf(
    rides.mapIt(
      (
        start: (lon: it.startLon, lat: it.startLat),
        finish: (lon: it.endLon, lat: it.endLat),
      )
    )
  )

proc riddenIn*(st: Session, a: Area): Ridden {.raises: [StoreError].} =
  ## Where the user's rides went on the map, every one of them.
  result = a.ridden
  let b = a.box
  for id in st.db.query(
    ActivityId,
    "select a.id from activity a join file f on f.id = a.file_id where f.user_id = :userId and " &
      inBox("a.id", "route", "geom", cornerMarks),
    userId = st.userId,
    west = b.minX,
    south = b.minY,
    east = b.maxX,
    north = b.maxY,
  ):
    var ways: seq[Way]
    for (lons, lats) in routeOf(st, id):
      ways.add toSeq(0 .. lons.high).mapIt((lon: lons[it], lat: lats[it]))
    result.add ways

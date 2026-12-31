## A small world for the page of the map: three rides on one road on the equator, a point a second (one the other way,
## one with a break), a climb that two of them rode and a segment; all selected.

import std/sequtils
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions
import ./[arrays, climbdata]

proc webWorld*(path: string) =
  ## Make it, in a new database.
  let s = openSession(path, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  var id = 0'i64
  proc ride(
      tag: string,
      start: int,
      speed: float,
      xs: seq[float],
      north = 0.0,
      breaks: seq[int] = @[],
  ) =
    inc id
    s.addRide("default", tag, start, speed, xs, northM = north, breaksAfter = breaks)
    var distance, fast: seq[(UnixTime, float)]
    var heart: seq[(UnixTime, int)]
    var t = start
    var far = 0.0
    for i, x in xs:
      if i > 0:
        far += abs(x - xs[i - 1])
        t += (if i - 1 in breaks: 60 else: 1)
      distance.add (UnixTime(t), far)
      fast.add (UnixTime(t), speed)
      heart.add (UnixTime(t), 120 + (i div 7) mod 30)
    s.db.putSeries(id, rdDistance, distance)
    s.db.putSeries(id, rdSpeed, fast)
    s.db.putHeart(id, heart)

  ride("a", 1_000_000, 10.0, eastbound(10.0))
  ride("b", 2_000_000, 8.0, eastbound(8.0), north = 4.0, breaks = @[400])
  var back = eastbound(9.0)
  back = toSeq(countdown(back.high, 0)).mapIt(back[it])
  ride("c", 3_000_000, 9.0, back, north = -4.0)
  s.db.execute("update activity_all set start_place = 'Here', name = 'Ride ' || id")
  for (name, x0, x1) in [("Cerro", 1000.0, 4000.0), ("Avenida", 3500.0, 5000.0)]:
    s.db.execute(
      """insert into sector(length_m, name, manual, route)
      values (:len, :name, 1, MakeLine(MakePointZ(:a, 0, 100, 4326), MakePointZ(:b, 0, 220, 4326)))""",
      len = x1 - x0,
      name = name,
      a = x0 * metre,
      b = x1 * metre,
    )
    let sector = s.db.scalar(int64, "select max(id) from sector")
    if name == "Cerro":
      s.db.execute(
        "insert into climb(sector_id, gain_m, gradient_pct) values (:id, 120, 4)",
        id = sector,
      )
    else:
      s.db.execute(
        "insert into segment(sector_id, path) values (:id, 'path ' || :id)", id = sector
      )
    s.db.execute(
      "insert into sector_selection(user_id, sector_id, n) values (:u, :s, (select count(*) from sector_selection))",
      u = s.userId,
      s = sector,
    )
  s.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :u, id, row_number() over (order by id) - 1 from activity",
    u = s.userId,
  )

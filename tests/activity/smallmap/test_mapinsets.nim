import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[extension, line]
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/summary/sections
from nimchoo/registry import extensions
import ../../support/[climbdata, climbrows]

const (columns, rows) = (60, 12)

proc inset(subject: string): SummaryInset =
  let found = extensions.get(summaryInsetPoint).filterIt(it.subject == subject)
  doAssert found.len == 1
  found[0]

func inStyle(p: Pictured, style: string): string =
  p.lines
    .mapIt(it.filterIt(it.styles == @[anyStyle(style)]).mapIt(it.text).join).join
    .replace(" ", "")

proc place(s: Session, id: int, name, code: string, population: int, eastM: float) =
  s.db.execute(
    """insert into feature(id, country, name, class, code, population, geom) values
       (:id, 'XX', :name, 'P', :code, :pop, MakePoint(cast(:lon as real), 0.005, 4326))""",
    id = id,
    name = name,
    code = code,
    pop = population,
    lon = eastM * metre,
  )

proc world(name: string): Session =
  ## The road, ridden once along all of its 5km and once 1km north of it; two towns by it, one of them abandoned.
  result = fresh(name)
  let user = result.db.scalar(string, "select name from user")
  let xs = toSeq(0 .. 500).mapIt(float(it) * 10)
  result.addRide(user, "road", 1_000_000, 10, xs)
  result.addRide(user, "north", 2_000_000, 10, xs, northM = 1000)
  result.db.execute(
    "insert into country(iso, name, geoname_id) values ('XX', 'Nowhere', 1)"
  )
  result.place(1, "Town", "PPL", 100, 2500)
  result.place(2, "Ruin", "PPLQ", 0, 500)

suite "smallmap: over the pages":
  test "the pages of the activities, the climbs and the segments have one, by the same key":
    let all = extensions.get(summaryInsetPoint)
    check all.mapIt(it.subject) == @["activities", "climbs", "segments"]
    check all.allIt(it.key == 'm' and it.name == "map")

  test "a ride: its route and the places by it, no other ride; what the cursor's row is about bright":
    let s = world("inset-ride")
    defer:
      s.close()
    let id = s.db.scalar(int64, "select min(id) from activity")
    let picture = inset("activities").draw(s, id, columns, rows)
    let whole = picture(none(Extent))
    check whole.lines.len == rows and whole.lines.allIt(it.width == columns)
    check whole.inStyle("em").len > 0 and whole.inStyle("hide").len == 0
    check whole.inStyle("place") == "Town"
    let part = picture(some(Extent(start: 1_000_000, finish: 1_000_250)))
    check part.chosen.isSome
    check part.inStyle("em").len < whole.inStyle("em").len
    check part.inStyle("hide").len > 0
    check picture(some(Extent(start: 5, finish: 6))).lines == whole.lines
      # (nowhere on the ride)

  test "where the user's rides start and end is marked, from the second":
    let s = world("inset-home")
    defer:
      s.close()
    let user = s.db.scalar(string, "select name from user")
    let id = s.db.scalar(int64, "select min(id) from activity")
    proc homes(): int =
      s.db.execute(
        """update activity_all set start_point = MakePoint(cast(:lon as real), 0.0, 4326),
             end_point = MakePoint(cast(:lon as real), 0.0, 4326) where start_epoch > 2000000""",
        lon = 2000 * metre,
      )
      inset("activities").draw(s, id, columns, rows)(none(Extent)).inStyle("home").count(
        "●"
      )

    s.addRide(user, "ride3", 3_000_000, 10, @[0.0, 10.0])
    check homes() == 0
    s.addRide(user, "ride4", 4_000_000, 10, @[0.0, 10.0])
    check homes() == 1

  test "a ride with no positions says so":
    let s = world("inset-none")
    defer:
      s.close()
    let id = s.db.scalar(int64, "select min(id) from activity")
    s.db.execute("delete from series where activity_id = :id", id = id)
    let p = inset("activities").draw(s, id, columns, rows)(none(Extent))
    check p.lines.mapIt(it.text) == @["no positions in the file"]

  test "a climb: itself, whatever the cursor's row, over every ride of the user there, not another's":
    let s = world("inset-climb")
    defer:
      s.close()
    s.db.execute(
      "insert into sector(length_m, name, route) values (3000, 'Road', GeomFromText(:route, 4326))",
      route =
        "LINESTRING Z(" & $(1000 * metre) & " 0 100, " & $(4000 * metre) & " 0 220)",
    )
    s.db.climbOfLast(120.0, 4.0)
    proc drawn(): Pictured =
      inset("climbs").draw(s, 1, columns, rows)(none(Extent))

    let both = drawn()
    check both.inStyle("em").len > 0 and both.inStyle("place") == "Town"
    check both.chosen.isNone
    check both.inStyle("start") == "●" and both.inStyle("finish") == "●"
    check inset("climbs").draw(s, 1, columns, rows)(
      some(Extent(start: 1_000_000, finish: 1_000_250))
    ) == both
    s.db.execute("insert into user(name, is_default) values ('other', 0)")
    s.db.execute(
      "update file set user_id = (select id from user where name = 'other') where name = 'north'"
    )
    check drawn().inStyle("hide").len in 1 ..< both.inStyle("hide").len

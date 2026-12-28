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

  test "a ride: its route and the places by it, over the roads ridden; what the cursor's row is about bright":
    let s = world("inset-ride")
    defer:
      s.close()
    let id = s.db.scalar(int64, "select min(id) from activity")
    let picture = inset("activities").draw(s, id, none(seq[int64]), 1.0, columns, rows)
    let whole = picture(none(About))
    check whole.lines.len == rows and whole.lines.allIt(it.width == columns)
    check whole.inStyle("em").len > 0 and whole.inStyle("hide").len == 0
    check whole.inStyle("ctxt").len > 0
    check whole.inStyle("place") == "Town"
    check whole.inStyle("start") == "●" and whole.inStyle("finish") == "●"
    let part = picture(some(stretch(1, 1_000_000, 1_000_250)))
    check part.marked
    check part.inStyle("em").len < whole.inStyle("em").len
    check part.inStyle("hide").len > 0 and part.inStyle("ctxt").len > 0
    check picture(some(stretch(1, 5, 6))).lines == whole.lines # (nowhere on the ride)
    let zone = picture(
      some(
        About(
          kind: abBand,
          bands: @[(Extent(start: 1_000_000, finish: 1_000_250), 3)],
          band: 3,
          styles: @[styleName"code"],
        )
      )
    )
    check zone.inStyle("code").len > 0 and zone.inStyle("hide").len > 0
    check zone.inStyle("em").len == 0

  test "a ride with no positions says so":
    let s = world("inset-none")
    defer:
      s.close()
    let id = s.db.scalar(int64, "select min(id) from activity")
    s.db.execute("delete from series where activity_id = :id", id = id)
    let p =
      inset("activities").draw(s, id, none(seq[int64]), 1.0, columns, rows)(none(About))
    check p.lines.mapIt(it.text) == @["no positions in the file"]

  test "a climb: itself, over every ride of the user there, not another's; on an effort, over its ride too":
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
      inset("climbs").draw(s, 1, none(seq[int64]), 1.0, columns, rows)(none(About))

    let both = drawn()
    check both.inStyle("em").len > 0 and both.inStyle("place") == "Town"
    check not both.marked
    check both.inStyle("start") == "●" and both.inStyle("finish") == "●"
    s.db.execute(
      """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
         select 1, min(id), 1000100, 1000400, 300, 1000 from activity"""
    )
    let picture = inset("climbs").draw(s, 1, none(seq[int64]), 1.0, columns, rows)
    check picture(some(stretch(1, 5, 6))) == both # (no effort then)
    let effort = picture(some(stretch(1, 1_000_100, 1_000_400)))
    check effort.marked # (named in the box's edge)
    for style in ["em", "place", "start", "finish"]:
      check effort.inStyle(style) == both.inStyle(style)
    let (ride, others) = (effort.inStyle("hide").len, effort.inStyle("ctxt").len)
    check ride > 0 and others > 0 and ride + others == both.inStyle("ctxt").len
    s.db.execute("insert into user(name, is_default) values ('other', 0)")
    s.db.execute(
      "update file set user_id = (select id from user where name = 'other') where name = 'north'"
    )
    check drawn().inStyle("ctxt").len in 1 ..< both.inStyle("ctxt").len

  test "wider, what the map is of is smaller, and all of it still there, for every subject that has one":
    let s = world("inset-wider")
    defer:
      s.close()
    for kind in ["climb", "segment"]:
      s.db.execute(
        "insert into sector(length_m, name, route) values (3000, 'Road', GeomFromText(:route, 4326))",
        route =
          "LINESTRING Z(" & $(1000 * metre) & " 0 100, " & $(4000 * metre) & " 0 220)",
      )
      if kind == "climb":
        s.db.climbOfLast(120.0, 4.0)
      else:
        s.db.execute(
          "insert into segment(sector_id, path) select max(id), 'a path' from sector"
        )
    for (subject, id) in {"activities": 1'i64, "climbs": 1, "segments": 2}:
      checkpoint subject
      proc size(wider: float): int =
        let drawn = inset(subject).draw(s, id, none(seq[int64]), wider, columns, rows)(
            none(About)
          )
        check drawn.inStyle("start").len > 0 and drawn.inStyle("finish").len > 0
        plain(drawn.inStyle("em")).width

      let (own, twice) = (size(1.0), size(2.0))
      check twice > 0 and abs(own - 2 * twice) <= 4
        # (in characters, less those under the discs)

  test "over the rides that the page says, if it does: none, or some":
    let s = world("inset-behind")
    defer:
      s.close()
    s.db.execute(
      "insert into sector(length_m, name, route) values (3000, 'Road', GeomFromText(:route, 4326))",
      route =
        "LINESTRING Z(" & $(1000 * metre) & " 0 100, " & $(4000 * metre) & " 0 220)",
    )
    s.db.climbOfLast(120.0, 4.0)
    let ids = s.db.query(int64, "select id from activity order by id")
    proc roads(behind: Behind): int =
      let drawn = inset("climbs").draw(s, 1, behind, 1.0, columns, rows)(none(About))
      check drawn.inStyle("em").len > 0 and drawn.inStyle("place") == "Town"
      drawn.inStyle("ctxt").len

    let every = roads(none(seq[int64]))
    check roads(some(newSeq[int64]())) == 0
    let (road, north) = (roads(some(@[ids[0]])), roads(some(@[ids[1]])))
    check road > 0 and north > road and road + north == every
      # (of the road, only what is beyond the climb is seen)
    check roads(some(ids)) == every

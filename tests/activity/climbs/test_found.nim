import std/[options, strutils, unittest]
import nimchoo/core/errors
import nimchoo/pkg/library/near/near
import nimchoo/pkg/library/ui/units
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/altitude/rules
import ../../support/climbdata

proc world(name: string): Session =
  ## A climb on the road of the test rides (on the equator, starting about 1 km east of 0,0), ridden twice, once
  ## selected.
  let s = fresh(name)
  addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
  addRide(s, "default", "two", 2_000_000, 6.0, eastbound(6.0))
  discard workOut(s)
  s

proc point(lat, lon: float): Option[Locus] =
  some(Locus(kind: loPoint, at: (lon: lon, lat: lat)))

suite "climbs: the climbs that criteria find":
  test "with none, every climb; a retired one never":
    let s = world("found-all")
    defer:
      s.close()
    let all = foundClimbs(s, climbCriteria()).ids
    check all.len == 1
    s.db.execute("update sector set retired = 1")
    check foundClimbs(s, climbCriteria()).ids.len == 0

  test "--ridden: those the selected activities went up":
    let s = world("found-ridden")
    defer:
      s.close()
    check foundClimbs(s, climbCriteria(ridden = true)).ids.len == 0
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) select :userId, min(id), (select count(*) from activity_selection where user_id = :userId) from activity",
      userId = s.userId,
    )
    check foundClimbs(s, climbCriteria(ridden = true)).ids.len == 1

  test "--from: those that start within the radius, measured on the ground":
    let s = world("found-from")
    defer:
      s.close()
    check foundClimbs(
      s, climbCriteria(start = point(0.0, 0.0), radius = some(Distance(2000.0)))
    ).ids.len == 1
    check foundClimbs(
      s, climbCriteria(start = point(0.0, 0.0), radius = some(Distance(500.0)))
    ).ids.len == 0 # (it starts about 1 km east)
    let far = foundClimbs(s, climbCriteria(start = point(1.0, 1.0)))
    check far.ids.len == 0 and far.notes == @[
      "starting near 1.0000,1.0000, within 10km"
    ]

  test "a place's name: the first of the places it may mean near which a climb starts":
    let s = world("found-place")
    defer:
      s.close()
    s.db.execute("insert into country(iso, name, geoname_id) values ('XX', 'X', 1)")
    for (id, name, pop, lon) in [(1, "Pico", 900, 40.0), (2, "Pico Alto", 0, 0.01)]:
      s.db.execute(
        "insert into feature(id, country, name, class, code, population, geom) values (:id, 'XX', :name, 'P', 'PPL', :pop, MakePoint(cast(:lon as real), 0.0, 4326))",
        id = id,
        name = name,
        pop = pop,
        lon = lon,
      )
    let f =
      foundClimbs(s, climbCriteria(start = some(Locus(kind: loName, name: "pico"))))
    check f.ids.len == 1
      # (Pico, the whole name, is 4,000 km away; Pico Alto, a word, is at the climb's start)
    check "Pico Alto" in f.notes[0] and "a word of its name" in f.notes[0]

  test "--near: those whose line passes within the radius":
    let s = world("found-near")
    defer:
      s.close()
    # (the climb runs east along the equator from about 1 km to 4 km: a point 2.5 km east is on it, not near its start)
    let onIt = point(0.0, 2500.0 * metre)
    check foundClimbs(s, climbCriteria(passes = onIt)).ids.len == 1
    check foundClimbs(s, climbCriteria(start = onIt, radius = some(Distance(1000.0)))).ids.len ==
      0
    let aside = point(0.02, 2500.0 * metre) # (about 2.2 km north of it)
    check foundClimbs(s, climbCriteria(passes = aside)).ids.len == 0
    check foundClimbs(s, climbCriteria(passes = aside, radius = some(Distance(3000.0)))).ids.len ==
      1

  test "--categories, --names, and --invert of them all together":
    let s = world("found-other")
    defer:
      s.close()
    for (gain, category) in [
      (79.9, none(Category)),
      (80.0, some(cat4)),
      (159.9, some(cat4)),
      (160.0, some(cat3)),
      (799.9, some(cat1)),
      (800.0, some(catHC)),
      (2000.0, some(catHC)),
    ]:
      s.db.execute("update climb set gain_m = :gain", gain = gain)
      check categoryFor(gain) == category
      for c in Category:
        check foundClimbs(s, climbCriteria(categories = @[c])).ids.len ==
          (if some(c) == category: 1 else: 0)
    check foundClimbs(s, climbCriteria(categories = @[cat4, catHC])).ids.len == 1
    check foundClimbs(s, climbCriteria(names = @["not yet named"])).ids.len == 1
    expect StoreError:
      discard foundClimbs(s, climbCriteria(names = @["nonesuch"]))
    expect StoreError:
      discard foundClimbs(s, climbCriteria(names = @["nonesuch"], invert = true))
    check foundClimbs(
      s,
      climbCriteria(
        names = @["not yet named"], categories = @[catHC, cat4], invert = true
      ),
    ).ids.len == 0

import std/[options, os, sequtils, strutils, unittest]
import nimchoo/core/[errors, extension, ids, optdoc]
import nimchoo/pkg/resource/db/[sqltext, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/values
import nimchoo/pkg/registry/upkeep/upkeep
import nimchoo/pkg/activity/bests/targets
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[testglobals, userdata]

let dir = getTempDir() / "nch-test-besttime"
let value =
  valuesOf(extensions.get(valuePoint), "activities").filterIt(it.name == "best-time")[0]
let item = value.item.get

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

suite "bests: the value best-time of the activities":
  test "of one item, a target, completed from what it may be typed as; the faster first; what it reads is kept by the task bests":
    check item.metavar == "TARGET" and not value.descending
    check item.completion.kind == ckWords and item.completion.words == targetNames()
    check "bests" in tasksReading(testGlobals("x.db"), value.tables)

  test "a target is found by its label or its category, case ignored; any other text is an error that lists them":
    let s = fresh("find")
    defer:
      s.close()
    check item.find(s, "10KM") == int64(ord(tg10km))
    check item.find(s, "+640m") == int64(ord(tgCat1))
    check item.find(s, "3cat") == int64(ord(tgCat3))
    check item.find(s, "HC") == int64(ord(tgCatHC))
    for shown in ["+160m·3cat", "+160m,3cat", "3"]:
      expect StoreError:
        discard item.find(s, shown)
    try:
      discard item.find(s, "12km")
      check false
    except StoreError as e:
      check "'12km' is not a target" in e.msg and "10km, 25km" in e.msg and
        "+800m, 4cat" in e.msg

  test "the figure is the ride's best over the target, and only that target's":
    let s = fresh("rows")
    defer:
      s.close()
    for tag in ["a", "b"]:
      fill(s, tag)
    let rides = s.db.query(ActivityId, "select id from activity order by id")
    for (ride, target, elapsed) in [
      (rides[0], tg10km, 900.0), (rides[0], tg25km, 2500.0), (rides[1], tg25km, 2400.0)
    ]:
      s.db.execute(
        "insert into best(activity_id, target, start_epoch, elapsed_s) values (:r, :t, 0, :e)",
        r = ride,
        t = int64(ord(target)),
        e = elapsed,
      )
    let q =
      sqlOf("select a.id, ") & value.sql & sqlOf(" from activity a, ") &
      item.rows(int64(ord(tg25km)), "target") & sqlOf(" order by a.id")
    check s.db.query((ActivityId, float), q) == @[
      (rides[0], 2500.0), (rides[1], 2400.0)
    ]

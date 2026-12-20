import std/[options, os, sequtils, strutils, unittest]
import nimchoo/core/ids
import nimchoo/pkg/resource/db/[sqltext, statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/tags/tag
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/shims

let dir = getTempDir() / "nch-test-tags"

proc fresh(name: string): Session =
  removeDir(dir / name)
  createDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

proc activity(s: Session, name: string): ActivityId =
  ## An activity (in a file of its own) of the session's user.
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:user, :name, :name, 0)",
    user = s.userId,
    name = name,
  )
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) select id, 0, 0, 10, 0, 10 from file where sha256 = :name",
    name = name,
  )
  ActivityId(s.db.scalar(int64, "select max(id) from activity"))

proc tag(text: string): Tag =
  parseTag(text).tag.get

proc matching(s: Session, patterns: varargs[string]): seq[int64] =
  ## The activities that have a tag matching every pattern.
  var ps: seq[TagPattern]
  for p in patterns:
    ps.add parsePattern(p).pattern.get
  s.db.query(
    int64, sqlOf("select a.id from activity a where 1") & tagsSql(ps) & " order by a.id"
  )

suite "tags: what a tag is":
  test "letters (accents too), digits, '-', '_' and ':'":
    for t in [
      "bike:cotic", "sport:cycling:road", "Arrayán", "año-2024", "bike_2", "a"
    ]:
      check parseTag(t).tag.isSome
      check parseTag(t).problem.isNone

  test "not empty, not starting with '-', nothing else (no space, no '*', no punctuation)":
    for t in ["", "-foo", "bike cotic", "bike:*", "a.b", "a/b", "a,b", "a?b", "a[b]"]:
      check parseTag(t).tag.isNone
      check parseTag(t).problem.isSome
    check parseTag("-foo").problem.get.contains("option")

  test "a pattern may hold '*' as well":
    check parsePattern("bike:*").pattern.isSome
    check parsePattern("*:road").pattern.isSome
    check parsePattern("-x*").pattern.isNone
    check parsePattern("a b*").pattern.isNone

  test "a tag and a pattern are folded as they are read: lower case, no accents":
    check $tag("Arrayán") == "arrayan"
    check $tag("Bike:Cotic") == "bike:cotic"
    check $parsePattern("Bike:*").pattern.get == "bike:*"

suite "tags: kept and matched":
  test "tags are kept folded, once, and go with their activity; a tag no activity has goes":
    let s = fresh("kept")
    defer:
      s.close()
    let a = s.activity("a")
    discard s.db.addTags(a, [tag("bike:Cotic"), tag("bike:cotic"), tag("Arrayán")])
    check s.tagsOf(a).mapIt($it) == @["arrayan", "bike:cotic"]
    let b = s.activity("b")
    discard s.db.addTags(b, [tag("BIKE:COTIC")])
    check s.db.scalar(int, "select count(*) from tag") == 2
      # (one tag, of two activities)
    s.db.execute("delete from activity_all where id = :id", id = a)
    check s.db.scalar(int, "select count(*) from activity_tag") == 1
    check s.db.query(string, "select name from tag") == @["bike:cotic"]

  test "a pattern matches whatever the case or accents; '*' is anything; several are \"and\"":
    let s = fresh("matched")
    defer:
      s.close()
    let a = s.activity("a")
    let b = s.activity("b")
    let c = s.activity("c")
    discard s.db.addTags(a, [tag("bike:cotic"), tag("sport:cycling:road")])
    discard s.db.addTags(b, [tag("bike:Brompton"), tag("sport:cycling")])
    discard s.db.addTags(c, [tag("sport:running"), tag("Arrayán")])
    check s.matching("bike:COTIC") == @[int64(a)]
    check s.matching("bike:*") == @[int64(a), int64(b)]
    check s.matching("sport:cycling") == @[int64(b)] # (exactly: not sport:cycling:road)
    check s.matching("sport:cycling*") == @[int64(a), int64(b)]
    check s.matching("sport:*:road") == @[int64(a)]
    check s.matching("arrayan") == @[int64(c)]
    check s.matching("bike:*", "sport:*:road") == @[int64(a)]
    check s.matching("bike:*", "sport:running").len == 0

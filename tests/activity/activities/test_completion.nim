## Completing the tags of `nch activities --tags` (src/nimchoo/pkg/activity/activities/completion.nim).

import std/[options, sequtils, strutils, unittest]
import nimchoo/core/ids
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/[made, session]
import nimchoo/pkg/activity/activities/[completion, sorting]
import nimchoo/pkg/activity/tags/tag
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/completiondb

proc addActivity(s: Session, name: string, tags: varargs[string]) =
  ## An activity of the user of `s`, with these tags.
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :name, 0)",
    userId = s.userId,
    name = name,
  )
  let f = s.db.scalar(int64, "select max(id) from file")
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) values (:fileId, 0, 0, 10, 0, 10)",
    fileId = f,
  )
  var ts: seq[Tag]
  for t in tags:
    ts.add parseTag(t).tag.get
  discard
    s.db.addTags(ActivityId(s.db.scalar(int64, "select max(id) from activity")), ts)

suite "completing tags":
  test "the tags of the user's activities, each once, that start with what is typed (case and accents aside)":
    let s = freshDb("tags")
    s.addActivity("a", "sport:cycling:road", "bike:Cotic")
    s.addActivity("b", "sport:cycling:road", "Arrayán")
    s.addActivity("c", "sport:running")
    s.addActivity("d")
    let g = s.completing()
    s.close()
    check completeTags(g, "") ==
      @["arrayan", "bike:cotic", "sport:cycling:road", "sport:running"]
    check completeTags(g, "sport:c") == @["sport:cycling:road"]
    check completeTags(g, "BIKE") == @["bike:cotic"]
    check completeTags(g, "arraya") == @["arrayan"]

  test "the words of --sort: every key; and after a colon the prefixes of the tags, the targets, the climbs":
    let s = freshDb("sort-keys")
    s.addActivity("a", "sport:cycling:road", "bike:Cotic")
    s.addActivity("b", "sport:running", "plain")
    let g = s.completing()
    s.close()
    let every = completeSortKeys(g, "")
    for key in ["start", "distance", "tag:", "best-time:", "climb-time:"]:
      check key in every
    check completeSortKeys(g, "tag:") == @["tag:bike", "tag:sport"]
    check completeSortKeys(g, "best-time:10k") == @["best-time:10km"]
    check completeSortKeys(g, "best-time:").allIt(it.startsWith("best-time:"))
    check completeSortKeys(g, "climb-time:").len == 0 # (there is no climb)

  test "another user's tags are not offered, and --user says whose are":
    let s = freshDb("tags-users")
    s.addActivity("a", "sport:cycling")
    discard s.makeUser(@[], "bob")
    let b =
      openSession(s.path, allFragments, some("bob"), allAccess, extensions = extensions)
    b.addActivity("b", "sport:running")
    b.close()
    let mine = s.completing()
    let bobs = s.completing("bob")
    s.close()
    check completeTags(mine, "") == @["sport:cycling"]
    check completeTags(bobs, "") == @["sport:running"]

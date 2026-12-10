import std/[options, os, strutils, unittest]
import nimchoo/core/ids
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/selection/selection
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/sources

let dir = getTempDir() / "nch-test-selection"

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

proc add(s: Session, sha: string, session = 0) =
  ## An activity of file `sha`, in the selection.
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :sha256, 0)",
    userId = s.userId,
    name = sha,
    sha256 = sha,
  )
  let f = s.db.scalar(int64, "select max(id) from file")
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) values (:fileId, :session, 0, 1, 0, 1)",
    fileId = f,
    session = session,
  )
  s.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :userId, max(id), (select count(*) from activity_selection where user_id = :userId) from activity",
    userId = s.userId,
  )

suite "selection: reading it":
  test "the selected ids, in order; nothing when empty":
    let s = fresh("ids")
    defer:
      s.close()
    check selectedIds(s).len == 0
    s.add "a"
    s.add "b"
    s.add "c"
    check selectedIds(s) == @[ActivityId(1), ActivityId(2), ActivityId(3)] and
      selectedCount(s) == 3
  test "only the user's own selection":
    let s = fresh("owner")
    defer:
      s.close()
    s.add "aa"
    s.db.execute("insert into user(name) values ('bob')")
    let bob = openSession(
      dir / "owner" / "x.db",
      allFragments,
      some("bob"),
      access = allAccess,
      extensions = extensions,
    )
    defer:
      bob.close()
    check selectedIds(bob).len == 0 and selectedCount(bob) == 0
    check selectedIds(s) == @[ActivityId(1)]
  test "the table is read in one place: every other package's query uses `selectedSql`":
    for f in sources("src/nimchoo"):
      if not f.path.startsWith("src/nimchoo/pkg/spine/selection/"):
        checkpoint f.path
        check "from activity_selection" notin f.text and
          "join activity_selection" notin f.text

suite "selection: replacing it":
  test "the new ids replace the old ones; an empty list empties it":
    let s = fresh("replace")
    s.add "a"
    s.add "b"
    s.add "c"
    let all = selectedIds(s)
    check all.len == 3
    s.replaceSelection(all[1 .. 2])
    check selectedIds(s) == all[1 .. 2]
    s.replaceSelection(@[])
    check selectedIds(s).len == 0
    s.close()
  test "it keeps the order it was given":
    let s = fresh("replaceorder")
    s.add "a"
    s.add "b"
    s.add "c"
    let all = selectedIds(s)
    s.replaceSelection(@[all[2], all[0], all[1]])
    check selectedIds(s) == @[all[2], all[0], all[1]]
    s.close()

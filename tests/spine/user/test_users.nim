import std/[options, os, unittest]
import nimchoo/pkg/library/ui/units
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/[session, users]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/userdata

let dir = getTempDir() / "nch-test-users"

proc fresh(name: string): string =
  result = dir / name
  removeDir(result)
  createDir(result)

suite "users: what a delete says":
  test "what is to go":
    check deleteText(@[counted(74, "activity", "activities")], "bob") ==
      "74 activities and user bob"
    check deleteText(@[counted(1, "activity", "activities")], "bob") ==
      "1 activity and user bob"
    check deleteText(
      @[counted(3, "activity", "activities"), counted(2, "note", "notes")], "bob"
    ) == "3 activities, 2 notes and user bob"
    check deleteText(@[], "bob") == "user bob"

suite "users: what belongs to a user":
  test "every table that names a user is emptied or goes with the user, so none is forgotten":
    let d = fresh("tables")
    let s =
      openSession(d / "x.db", allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    var withUser: seq[string]
    for table in s.db.query(
      string, "select name from sqlite_master where type = 'table'"
    ):
      for column in s.db.query(
        string, "select name from pragma_table_info(:table)", table = table
      ):
        if column == "user_id":
          withUser.add table
    check "file" in withUser and "seen_file" in withUser # (the query finds the tables)
    for t in withUser:
      # (deleting the user row clears the table: nothing is kept in step by hand)
      check s.db.scalar(
        int,
        "select count(*) from pragma_foreign_key_list(:table) where \"from\" = 'user_id' and \"table\" = 'user' and on_delete = 'CASCADE'",
        table = t,
      ) == 1

  test "removing takes the user and everything under them":
    let d = fresh("remove")
    openSession(d / "x.db", allFragments, access = allAccess, extensions = extensions)
      .close()
    addUser(d / "x.db", "bob")
    let bob = openSession(
      d / "x.db", allFragments, some("bob"), access = allAccess, extensions = extensions
    )
    fill(bob, "bobs")
    deleteUser(bob, findUser(bob, "bob"))
    check bob.db.scalar(int, "select count(*) from user where name = 'bob'") == 0
    for t in tables:
      check bob.count(t) == 0
    bob.close()

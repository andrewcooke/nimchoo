## Writing the `user` table, which this package owns (every package's per-user table refers to it): the code that
## manages users (`nch users`) asks for these and does not write the table itself.  Everything belongs to a user through
## `on delete cascade`, so deleting the row removes it all (a test checks every table with a `user_id`).

import std/[strformat, strutils]
import ../../resource/db/[statement, store]
import ../../../core/errors

{.push raises: [].}

proc addUser*(st: Store, name: string) {.raises: [StoreError].} =
  ## Make a user (not the default).
  st.db.execute("insert into user(name) values (:name)", name = name)

proc renameUser*(st: Store, id: UserId, name: string) {.raises: [StoreError].} =
  st.db.execute("update user set name = :name where id = :id", name = name, id = id)

proc setDefaultUser*(st: Store, id: UserId) {.raises: [StoreError].} =
  ## Make `id` the default user (the old one stops being; both or neither, inside the caller's transaction or alone: a
  ## savepoint nests).
  st.db.execScript("savepoint default_user")
  var done = false
  try:
    st.db.execute("update user set is_default = 0 where is_default = 1")
    st.db.execute("update user set is_default = 1 where id = :id", id = id)
    st.db.execScript("release default_user")
    done = true
  finally:
    if not done:
      st.db.execScript("rollback to default_user")
      st.db.execScript("release default_user")

proc deleteUser*(st: Store, id: UserId) {.raises: [StoreError].} =
  ## Delete the user and everything they have (`on delete cascade`).  If it was the default another becomes the
  ## default, or if there is none a new empty one is made, the next time the database is opened.
  st.db.execute("delete from user where id = :id", id = id)
  st.reclaim()

func deleteText*(parts: seq[string], user: string): string =
  ## What goes when a user is deleted: "74 activities and user bob", "3 activities, 2 notes and user bob" (the parts are
  ## what the packages say the user has: `user/has`), "user bob" if they say nothing.
  if parts.len == 0:
    fmt"user {user}"
  else:
    fmt"""{parts.join(", ")} and user {user}"""

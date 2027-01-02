## What a new user starts with: an extension point of this package, to which the packages that keep something for each
## user contribute what to set up when one is made (`models`: an impulse and two models).  Both ways a user is made,
## `nch users --add` and the first user of a new database, go through `makeUser`, so neither can miss them.

import ../../../core/[errors, extension, ids]
import ../../resource/db/[statement, store]

{.push raises: [].}

type UserMade* = object
  setUp*: proc(db: DbConn, user: UserId) {.nimcall, raises: [StoreError].}
    ## give the new user what they start with

const userMadePoint* = extensionPoint(UserMade, "user/made")
  ## What a package sets up for a new user.

proc makeUser*(
    st: Store, made: seq[UserMade], name: string, isDefault = false
): UserId {.raises: [StoreError].} =
  ## Make a user (the default, if `isDefault`: the caller sees that there is no other) and set up what each package
  ## gives a new user (`made`, the contributions of `userMadePoint`); its id.
  st.db.execute(
    "insert into user(name, is_default) values (:name, :isDefault)",
    name = name,
    isDefault = (if isDefault: 1 else: 0),
  )
  result = UserId(st.db.scalar(int64, "select last_insert_rowid()"))
  for m in made:
    m.setUp(st.db, result)

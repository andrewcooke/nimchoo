## The users, and which one a command works for.
##
## Very lightweight: people sharing a computer.  This package owns the tables `user`, `user_profile` (the user's
## threshold heart rate, `fthr`) and `user_zone` (their heart-rate zones, three to nine: `zones.nim`), and every other
## package's per-user table refers to `user` and so depends on this package.  Exactly one user is the default, the one a
## command works on without `--user`; the first is made when a database is first opened, and if the default is deleted
## another becomes it.  Deleting a user deletes everything they have, by `on delete cascade` (a test checks that every
## table with a `user_id` has it as a foreign key with `on delete cascade`).
##
## * `openSession()` finds the user a command works for and gives a `Session` (the store, the user's id and name); a
##   `Session` converts to a `Store`, so only code that needs the user says `Session`.
## * `nch users` is a command of this package: make, rename, set the FTHR and zones of users, choose the default,
##   delete.  A user's name is the key for `--user`, and users are never made by accident (`--add`).  Changing an FTHR
##   or the zones makes `models` work its impulses out again, by a trigger of its own.
## * The extension point `user/has`: the packages whose data hangs off a user contribute a count with its name
##   (`importer`: the activities).  `nch users` shows each as a column and says them when it asks before a delete.
## * The extension point `user/made`: the packages that keep something for each user contribute what a new user starts
##   with (`models`: an impulse and two models).  Every user is made by `made.makeUser`, which sets it up.

import ../../../core/manifest
import ./[command, has, made]

const package* = Package(
  depends: @["args", "db", "ui"],
  fragments: @[
    fragment("001-schema.sql") # user, user_profile, user_zone
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "the users: make, rename, set the threshold heart rate",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  defines: @[
    pointDecl(
      userHasPoint,
      ptkReachUp,
      summary =
        "what packages say a user has, for `nch users`: a count with its name (the activities)",
    ),
    pointDecl(
      userMadePoint,
      ptkReachUp,
      summary = "what packages set up for a new user (models of fitness and fatigue)",
    ),
  ],
)

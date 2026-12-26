## What is given to users by hand, kept in the script of settings (`db/given`): a line for each user made, and for each
## thing set of each.  The user every new database has (`session.defaultUser`) is not made by a line, so a new name for
## it is a line of its own, before the others, which use that name.  (A database made again has that user even if it was
## deleted.)

import std/options
import ../../../core/globals
import ../../library/ui/[quantity, units]
import ../../resource/db/given
import ./zones

{.push raises: [].}

const edit = "--edit"

func about(user, option: string): Setting =
  @["users", edit, user, option]

func isRename(words: Setting): bool =
  words.len == 5 and words[0 .. 1] == @["users", edit] and words[3] == "--rename"

func named(words: Setting, user: string): bool =
  ## Whether the line is about the user: it changes or makes them, or is for them (`--user NAME ...`).
  words.len > 2 and (
    (words[0] == "users" and words[2] == user) or
    (words[0] == "--user" and words[1] == user)
  )

proc keepMade*(g: Globals, db, user: string) =
  ## A user was made.
  g.keep(db, @["users", "--add", user])

proc keepFthr*(g: Globals, db, user: string, fthr: Option[int]) =
  ## The FTHR was set, or forgotten (none).
  if fthr.isSome:
    g.keep(db, about(user, "--fthr"), @[$quHeartRate.written(float(fthr.get))])
  else:
    g.forget(db, about(user, "--fthr"))

proc keepZones*(g: Globals, db, user: string, zones: Option[Zones]) =
  ## The zones were set, or forgotten (none).
  if zones.isSome:
    g.keep(db, about(user, "--zones"), @[showZones(zones.get)])
  else:
    g.forget(db, about(user, "--zones"))

proc keepDefault*(g: Globals, db, user: string) =
  ## The user was made the default one: no other is.
  proc each(words: Setting): Setting =
    if words.len == 4 and words[0 .. 1] == @["users", edit] and words[3] == "--default":
      @[]
    else:
      words

  g.reword(db, each)
  g.keep(db, about(user, "--default"))

proc keepRenamed*(g: Globals, db, old, new: string) =
  ## The user `old` is called `new`: every line that names them says so.
  proc each(words: Setting): Setting =
    result = words
    if words.isRename:
      if words[4] == old:
        result[4] = new
    elif words.named(old):
      result[if words[0] == "users": 2 else: 1] = new

  g.reword(db, each)
  var made = false
  proc look(words: Setting): Setting =
    made =
      made or words == @["users", "--add", new] or (words.isRename and words[4] == new)
    words

  g.reword(db, look)
  if not made: # (the user a new database has)
    g.keep(db, about(old, "--rename"), @[new], first = true)

proc forgetUser*(g: Globals, db, user: string) =
  ## The user was deleted.
  proc each(words: Setting): Setting =
    if words.named(user) or (words.isRename and words[4] == user):
      @[]
    else:
      words

  g.reword(db, each)

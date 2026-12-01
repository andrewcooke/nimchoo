## The command line of `nch db`, parsed.  Pure.

import ../util/args/args

{.push raises: [].}

type
  DbAction* = enum
    daShow ## say where the database is, how big, and what it holds, table by table
    daDelete

  Params* = object
    case action*: DbAction
    of daShow, daDelete:
      discard

  Raw = object ## what the options fill in
    help: bool

func dbSpec*(): Spec[Raw] =
  ## The options of `nch db`, and its modes (one for each `DbAction`).
  Spec[Raw](
    modes: @[
      daShow: mode("", ~"say what the database holds"),
      daDelete: mode("--delete", ~"delete the database"),
    ],
    opts: @[
      custom(
        Raw,
        ["--delete"],
        false,
        "",
        ~"delete the database file, and with it the users and all their data: files, activities, climbs, landmarks, names.  (The cache survives, so nothing is downloaded again.  To delete less: `nch activities --all --delete` keeps the users, `nch climbs --all --delete` keeps the activities.)  The next command that needs a database makes a new one.",
        body = fine, # (the mode says it)
      ),
      helpFlag(Raw),
    ],
  )

func finish(mode: DbAction, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found.
  parsedOk(Params(action: mode))

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes.
  parseModes(args, dbSpec(), Raw(), finish)

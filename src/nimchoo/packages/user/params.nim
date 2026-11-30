## The command line of `nch users`, parsed.  Pure.

import ../util/args/args
import ./completion
import std/[options, sequtils, strutils]

{.push raises: [].}

const
  minFthr = 80
  maxFthr = 230
  maxNameLength* = 32

type
  UserAction* = enum
    uaList ## show the users
    uaAdd
    uaEdit
    uaDelete

  FthrKind* = enum
    fkKeep
    fkSet
    fkClear

  FthrChange* = object ## what to do to the threshold heart rate
    case kind*: FthrKind
    of fkSet:
      bpm*: int
    of fkKeep, fkClear:
      discard

  NewUser* = object
    name*: string
    fthr*: Option[int]
    makeDefault*: bool

  EditUser* = object ## `--edit NAME`: at least one change
    name*: string
    fthr*: FthrChange
    rename*: Option[string]
    makeDefault*: bool

  DeleteUser* = object
    name*: string

  Params* = object
    case action*: UserAction
    of uaList:
      discard
    of uaAdd:
      add*: NewUser
    of uaEdit:
      edit*: EditUser
    of uaDelete:
      delete*: DeleteUser

  Raw = object ## what the options fill in
    help, makeDefault, clearFthr: bool
    name, rename: string
    fthr: Option[int]

func validUserName*(s: string): bool =
  ## 1 to 32 characters: letters, digits, `_`, `.` and `-` (not first).  A name is used after
  ## `--user` and in comma-separated lists (`--users a,b`), so it holds nothing that would break either.
  if s.len == 0 or s.len > maxNameLength or s[0] == '-':
    return false
  for c in s:
    if c notin {'a' .. 'z', 'A' .. 'Z', '0' .. '9', '_', '.', '-'}:
      return false
  true

func parseFthr*(s: string): Option[int] =
  ## A whole number of bpm, 80 to 230.
  try:
    let n = parseInt(s)
    if n >= minFthr and n <= maxFthr:
      return some(n)
  except ValueError:
    discard
  none(int)

const notAName = " letters, digits, _ . -, not starting with -)"

func userModes(): seq[Mode] =
  ## The modes, in the order of `UserAction`.
  @[
    mode("", ~"show the users"),
    mode("--add NAME [--fthr BPM] [--default]", ~"make a user"),
    mode(
      "--edit NAME ([--fthr BPM | --clear-fthr] [--rename NEW] [--default])",
      ~"change a user",
    ),
    mode("--delete NAME", ~"delete a user"),
  ]

func userSpec*(): Spec[Raw] =
  ## The options of `nch users`, and its modes.
  Spec[Raw](
    modes: userModes(),
    opts: @[
      custom(
        Raw,
        ["--add"],
        true,
        "NAME",
        ~"make the user NAME (users are never made by accident: it must be asked for)",
        body = (p.name = value; fine),
      ),
      custom(
        Raw,
        ["--edit"],
        true,
        "NAME",
        ~"change the user NAME: one or more of `--fthr` or `--clear-fthr`, `--rename`, `--default`",
        completion = completesFrom(completeUsers),
        body = (p.name = value; fine),
      ),
      custom(
        Raw,
        ["--fthr"],
        true,
        "BPM",
        ~"the user's functional threshold heart rate: the highest rate they can sustain for about an hour (80 to 230).  Heart-rate zones, and so training impulse, are worked out from it.",
        body = (
          block:
            p.fthr = parseFthr(value)
            if p.fthr.isNone:
              return refuse(
                ~"`--fthr` is a whole number of beats per minute, {minFthr} to {maxFthr} (not '{value}')"
              )
            fine
        ),
      ),
      flag(Raw, ["--clear-fthr"], clearFthr, ~"forget the user's threshold heart rate"),
      custom(
        Raw,
        ["--rename"],
        true,
        "NEW",
        ~"change the user's name",
        body = (
          block:
            if not validUserName(value):
              return refuse(
                ~"'{value}' is not a name for a user (1 to {maxNameLength}{notAName}"
              )
            p.rename = value
            fine
        ),
      ),
      flag(
        Raw,
        ["--default"],
        makeDefault,
        ~"make the user the default: the one used when there is no `--user`",
      ),
      custom(
        Raw,
        ["--delete"],
        true,
        "NAME",
        ~"delete the user and everything they have (files, activities, ...); if they were the default another user becomes it.  It asks first (`-y` answers yes).  (To keep the user and delete only their data: `nch activities --all --delete` with `--user NAME` before it.)",
        completion = completesFrom(completeUsers),
        body = (p.name = value; fine),
      ),
      helpFlag(Raw),
    ],
    hint: proc(arg: string): Line {.nimcall, raises: [].} =
      ~" (to make a user: `--add {arg}`; to change one: `--edit {arg}`)",
  )

func finish(mode: UserAction, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found (the modes say what goes together).
  case mode
  of uaList:
    parsedOk(Params(action: uaList))
  of uaAdd:
    if not validUserName(raw.name):
      return problemWith[Params](
        ~"'{raw.name}' is not a name for a user (1 to {maxNameLength}{notAName}"
      )
    parsedOk(
      Params(
        action: uaAdd,
        add: NewUser(name: raw.name, fthr: raw.fthr, makeDefault: raw.makeDefault),
      )
    )
  of uaEdit:
    let fthr =
      if raw.fthr.isSome:
        FthrChange(kind: fkSet, bpm: raw.fthr.get)
      elif raw.clearFthr:
        FthrChange(kind: fkClear)
      else:
        FthrChange(kind: fkKeep)
    parsedOk(
      Params(
        action: uaEdit,
        edit: EditUser(
          name: raw.name,
          fthr: fthr,
          rename: (if raw.rename.len > 0: some(raw.rename)
          else: none(string)),
          makeDefault: raw.makeDefault,
        ),
      )
    )
  of uaDelete:
    parsedOk(Params(action: uaDelete, delete: DeleteUser(name: raw.name)))

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes (`userModes`).
  parseModes(args, userSpec(), Raw(), finish)

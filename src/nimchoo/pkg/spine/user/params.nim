## The command line of `nch users`, parsed.  Pure.

import std/[options, sequtils, strutils]
import ../../library/args/args
import ../../library/ui/units
import ./[completion, zones]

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

  ChangeKind* = enum
    ckKeep
    ckSet
    ckClear

  Change*[T] = object ## what to do to a value of the profile
    case kind*: ChangeKind
    of ckSet:
      value*: T
    of ckKeep, ckClear:
      discard

  NewUser* = object
    name*: string
    fthr*: Option[int]
    zones*: Option[Zones]
    makeDefault*: bool

  EditUser* = object ## `--edit NAME`: at least one change
    name*: string
    fthr*: Change[int]
    zones*: Change[Zones]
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
    help, makeDefault, clearFthr, clearZones: bool
    name, rename: Option[string] ## (the modes say when NAME is there)
    fthr: Option[int]
    zones: Option[Zones]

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
  ## A whole number of bpm, 80 to 230 (`154bpm`, `154`).
  try:
    let n = parseInt(s.withoutUnit("bpm"))
    if n >= minFthr and n <= maxFthr:
      return some(n)
  except ValueError:
    discard
  none(int)

const notAName = " letters, digits, _ . -, not starting with -)"

func userModes(): seq[Mode] =
  ## The modes, one for each `UserAction`.
  @[
    uaList: mode("", ~"show the users"),
    uaAdd:
      mode("--add NAME [--fthr BPM] [--zones PCT,PCT...] [--default]", ~"make a user"),
    uaEdit: mode(
      "--edit NAME ([--fthr BPM | --clear-fthr] [--zones PCT,PCT... | --clear-zones] [--rename NEW] [--default])",
      ~"change a user",
    ),
    uaDelete: mode("--delete NAME", ~"delete a user"),
  ]

func userSpec*(): Spec[Raw] =
  ## The options of `nch users`, and its modes.
  Spec[Raw](
    modes: userModes(),
    opts: @[
      custom(
        Raw,
        ["--add"],
        "NAME",
        ~"make the user NAME (users are never made by accident: it must be asked for)",
        body = (p.name = some(value); fine),
      ),
      custom(
        Raw,
        ["--edit"],
        "NAME",
        ~"change the user NAME: one or more of `--fthr` or `--clear-fthr`, `--zones` or `--clear-zones`, `--rename`, `--default`",
        completion = completesFrom(completeUsers),
        body = (p.name = some(value); fine),
      ),
      custom(
        Raw,
        ["--fthr"],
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
        ["--zones"],
        "PCT,PCT...",
        ~"the upper limits of the user's heart-rate zones, all but the last, as percentages of their threshold heart rate: {minEdges} to {maxEdges} of them, so {minEdges + 1} to {maxEdges + 1} zones (default {showZones(defaultZones)}: British Cycling's six).  Training impulse is worked out from them (`nch models`: a model's `zero` and `one` are zones).",
        body = (
          block:
            p.zones = parseZones(value)
            if p.zones.isNone:
              return refuse(
                ~"`--zones` is {minEdges} to {maxEdges} percentages of the threshold heart rate, above 0 and increasing, like {showZones(defaultZones)} (not '{value}')"
              )
            fine
        ),
      ),
      flag(
        Raw,
        ["--clear-zones"],
        clearZones,
        ~"go back to the default zones ({showZones(defaultZones)})",
      ),
      custom(
        Raw,
        ["--rename"],
        "NEW",
        ~"change the user's name",
        body = (
          block:
            if not validUserName(value):
              return refuse(
                ~"'{value}' is not a name for a user (1 to {maxNameLength}{notAName}"
              )
            p.rename = some(value)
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
        "NAME",
        ~"delete the user and everything they have (files, activities, ...); if they were the default another user becomes it.  It asks first (`-y` answers yes).  (To keep the user and delete only their data: `nch activities --all --delete` with `--user NAME` before it.)",
        completion = completesFrom(completeUsers),
        body = (p.name = some(value); fine),
      ),
      helpFlag(Raw),
    ],
  )

func change[T](given: Option[T], clear: bool): Change[T] =
  ## (the modes say that not both are given)
  if given.isSome:
    Change[T](kind: ckSet, value: given.get)
  elif clear:
    Change[T](kind: ckClear)
  else:
    Change[T](kind: ckKeep)

func finish(mode: UserAction, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found (the modes say what goes together).
  case mode
  of uaList:
    parsedOk(Params(action: uaList))
  of uaAdd:
    if not validUserName(raw.name.get):
      return problemWith[Params](
        ~"'{raw.name.get}' is not a name for a user (1 to {maxNameLength}{notAName}"
      )
    parsedOk(
      Params(
        action: uaAdd,
        add: NewUser(
          name: raw.name.get,
          fthr: raw.fthr,
          zones: raw.zones,
          makeDefault: raw.makeDefault,
        ),
      )
    )
  of uaEdit:
    parsedOk(
      Params(
        action: uaEdit,
        edit: EditUser(
          name: raw.name.get,
          fthr: change(raw.fthr, raw.clearFthr),
          zones: change(raw.zones, raw.clearZones),
          rename: raw.rename,
          makeDefault: raw.makeDefault,
        ),
      )
    )
  of uaDelete:
    parsedOk(Params(action: uaDelete, delete: DeleteUser(name: raw.name.get)))

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes (`userModes`).
  parseModes(args, userSpec(), Raw(), finish)

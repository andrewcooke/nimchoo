## `nch --config`: the settings in force (the database, its schema, the user, the theme, the log, the cache, the access
## model) and the variables of the environment that nch reads, with what each is for.  Part of `nch`, not a package: it
## needs the whole registry.

import std/[options, os, sequtils, strformat, strutils]
import ./registry as generated
import ./core/[access, errors, globals, logfile, markup, tabular]
import ./pkg/format/fit/default
import ./pkg/library/ui/[laidout, style, units]
import ./pkg/library/version/version
import ./pkg/library/zoneinfo/zoneinfo
import ./pkg/resource/cache/cache
import ./pkg/resource/db/store
import ./pkg/spine/user/session

{.push raises: [].}

proc fragmentLines*(path: string): seq[string] =
  ## What the database file has had applied, against what this program has: the fragments are the SQL that makes the
  ## tables, in the order the program applies them (`db` package).
  let program = generated.schema
  let what = fmt"the schema has {program.len} fragments"
  if not fileExists(path):
    return @[fmt"{what}; no database was found"]
  var have: seq[(string, string)]
  try:
    have = appliedFragments(path)
  except StoreError as e:
    return @[fmt"{what}; database: {e.msg}"]
  var differences: seq[string]
  for (name, sum) in have:
    let known = program.filterIt(it.name == name)
    if known.len == 0:
      differences.add fmt"{name}: is present but unexpected (from a newer version?); database cannot be used"
    elif known[0].checksum != sum:
      differences.add fmt"{name}: is present but modified (bad checksum; different version?); database cannot be used"
  for f in program:
    if have.allIt(it[0] != f.name):
      differences.add fmt"{f.name}: is pending (will be applied when database is used)"
  if differences.len == 0:
    return @[fmt"{what}; the database contains all (checksums ok; no others)"]
  @[fmt"{what}; the database contains {have.len}:"] & differences

proc userText(g: Globals, path: string): string =
  ## The user the commands work on: its name, "(default)" if it is the default one, and where it was named if not by
  ## being that.
  let (named, source) = userAndSource(g.user)
  if not fileExists(path):
    return named.get("the default user") & " (there is no database yet)"
  var ro = g
  ro.readOnly = true
  try:
    let st = openSession(ro)
    defer:
      st.close()
    var notes: seq[string]
    if st.isDefault:
      notes.add "default"
    if source != usDefault:
      notes.add fmt"from {source}"
    result = st.userName & (if notes.len > 0: " (" & notes.join("; ") & ")"
    else: "")
  except StoreError as e:
    result = e.msg

type EnvVar = tuple[name: string, what: Line, default: Option[string], isPath: bool]

proc environment(): seq[EnvVar] =
  ## The variables of the environment that nch reads, what each is for, and what is used when it is not set.
  let home = envOpt("HOME")
  func under(p: string): Option[string] =
    (if home.isSome: some(home.get / p) else: none(string))

  @[
    (
      "NCH_DB",
      ~"the database file (`--db` takes precedence)",
      some(defaultDbPath()),
      true,
    ),
    (
      "NCH_LOG",
      ~"the log file; no log if set to empty string",
      logPath(none(string), envOpt("XDG_STATE_HOME"), home),
      true,
    ),
    (
      "NCH_CACHE",
      ~"the cache directory",
      cachePath(none(string), envOpt("XDG_CACHE_HOME"), home),
      true,
    ),
    (
      "XDG_DATA_HOME",
      ~"the data directory; database location if `$NCH_DB` is not set",
      under(".local/share"),
      true,
    ),
    (
      "XDG_STATE_HOME",
      ~"the state directory; log location if `$NCH_LOG` is not set",
      under(".local/state"),
      true,
    ),
    (
      "XDG_CACHE_HOME",
      ~"where the cache goes (in `nch/`) when `$NCH_CACHE` is not set",
      under(".cache"),
      true,
    ),
    (
      "HOME",
      ~"your directory, in which the directories above are when they are not set",
      none(string),
      true,
    ),
    ("NO_COLOR", ~"if set, disable terminal colour output", none(string), false),
    (
      "TERM",
      ~"the kind of terminal; if `dumb`, no colour, window or progress line",
      none(string),
      false,
    ),
    ("NCH_USER", ~"the user (`--user` takes precedence)", none(string), false),
    ("NCH_THEME", ~"the theme (`--theme` takes precedence)", none(string), false),
    (
      "COLORFGBG",
      ~"if set, used to choose the theme when no other setting gives one",
      none(string),
      false,
    ),
    ("TZDIR", ~"the directory of the rules of the time zones", some(systemZones), true),
    (
      "BASH_COMPLETION_USER_DIR",
      ~"where `nch --install-completion` puts its script (in `completions/`)",
      some(getDataDir() / "bash-completion"),
      true,
    ),
    (
      "NCH_PROFILE",
      ~"if set, an import says how long each of its steps took",
      none(string),
      false,
    ),
  ]

type Config* = object
  ## the settings in force, each a label and its value, and the variables of the environment, each its name, its value
  ## and what it is for
  settings*, environment*: seq[seq[Line]]

proc environmentRows(): seq[seq[Line]] =
  ## The variables of the environment: the value of each (or what is used when it is not set, "(default)"), and what
  ## it is for.
  for v in environment():
    let given = envOpt(v.name)
    let value =
      if given.isSome:
        (
          if v.isPath and given.get.len > 0: ~"<file {given.get}>"
          else: plain(given.get)
        )
      elif v.default.isSome:
        ~"<file {v.default.get}> (default)"
      else:
        ~"not set (default)"
    result.add @[~"<code {v.name}>", value, v.what]

proc configOf*(g: Globals, commands: seq[string]): Config =
  ## The settings in force, and where each came from (a path in `file`); and the variables of the environment.
  var rows: seq[seq[Line]]
  func row(label: string, value: Line): seq[Line] =
    @[plain(label), value]

  func row(label, value: string): seq[Line] =
    row(label, plain(value))

  func pathOr(path: Option[string], otherwise: string): Line =
    if path.isSome:
      ~"<file {path.get}>"
    else:
      plain(otherwise)
  rows.add row("version", versionString)
  let (path, origin) = dbPathAndSource(g.dbPath)
  let source =
    case origin
    of dsOption: "--db"
    of dsEnvironment: "$NCH_DB"
    of dsDefault: "the default"
  var state = "not made yet"
  try:
    if fileExists(path):
      state = $humanBytes(getFileSize(path))
  except OSError:
    state = "cannot be read"
  rows.add row("database", ~"<file {path}>  ({source}; {state})")
  rows.add row("schema", fragmentLines(path).join("\n"))
  rows.add row("user", userText(g, path))
  rows.add row(
    "network",
    if g.offline:
      ~"not used (`--no-network`)"
    else:
      ~"used",
  )
  rows.add row(
    "window",
    case g.window
    of wcDefault:
      ~"for `nch` alone (`--window` for every result that does not fit, `--no-window` for none)"
    of wcWindow:
      ~"where a result does not fit (`--window`)"
    of wcNoWindow:
      ~"not used (`--no-window`)",
  )
  rows.add row(
    "style",
    case g.painting[osOut]
    of pnColour:
      ~"in the theme's colours"
    of pnPlain:
      ~"without colour (not a terminal, or `$NO_COLOR`)"
    of pnMarkup:
      ~"written as markup (`--no-style`)",
  )
  rows.add row("FIT profile", profileInUse())
  rows.add row(
    "theme",
    if g.theme.name.len > 0:
      (
        case g.theme.file.kind
        of tfProgram:
          ~"{g.theme.name}  ({g.theme.origin}; {g.theme.file.kind})"
        of tfCarried, tfEdited, tfOwn:
          ~"{g.theme.name}  ({g.theme.origin}) <file {g.theme.file.path}>  ({g.theme.file.kind})"
      )
    else:
      ~"none: the terminal's own text",
  )
  let log = envLogPath()
  rows.add row("log", pathOr(log, "off (NCH_LOG is empty)"))
  let cache = cacheDir()
  rows.add row("cache", pathOr(cache, "none (no HOME)"))
  rows.add row(
    "access",
    case g.access.mode
    of amEnforce: "enforced: a package that touches the table of another is refused"
    of amOff: "off"
    ,
  )
  rows.add row("commands", commands.join(", "))
  Config(settings: rows, environment: environmentRows())

func laidOf*(c: Config, room: Room): Laid =
  ## The settings as the window shows them: a table without headings, then the environment's, each at its natural
  ## width.
  tableOf(ruledRows(grid(c.settings.mapIt(row(it))), room.boundless), room) &
    textOf(@[~""], room) &
    tableOf(
      ruledRows(
        grid(@["variable", "value", "meaning"], c.environment.mapIt(row(it))),
        room.boundless,
      ),
      room,
    )

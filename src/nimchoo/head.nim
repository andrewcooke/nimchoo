## What `nch` does with its command line (`src/nch.nim` is only `quit runNch(...)`, so that this can be tested): a thin
## dispatcher.  Each command is declared by the package that provides it (in its `package.nim`: its name, a summary and
## `run(globals, args): int`; see core/globals.nim for the exit codes), and the generated registry lists them all.  Options
## that every command can use (which database, which user) come before the command name and are parsed here.

import std/[algorithm, options, sequtils, sets, strformat, strutils, terminal]
import ./core/[globals, manifest, registry as packageRegistry, theme]
import ./[completion, introspect, settings]
import ./packages/cache/cache
import ./packages/themes/choose
import ./packages/ui/live
import ./packages/user/completion as userCompletion
import ./packages/util/args/[args, usage]
import ./registry
import ./core/logfile
import ./packages/util/version/version
import ./packages/util/zip/zipchild

{.push raises: [].}

const allCommands* = (registry.commands & @[packagesCommand]).sortedByIt(it.name)
  ## the commands of the packages, and those `nch` provides itself

type Head* = object ## The options before the command name.
  g: Globals
  help, version, config: bool
  theme: Option[string] ## `--theme`
  dropOnTie: TieDrop ## `--drop-on-tie`
  install: Option[Shell] ## `--install-completion`

func takeDrop(p: var Head, value: string): Problem =
  ## `--drop-on-tie inner|outer`.
  try:
    p.dropOnTie = parseEnum[TieDrop](value)
    fine
  except ValueError:
    refuse(~"`--drop-on-tie` is inner or outer, not '{value}'")

func takeShell(p: var Head, value: string): Problem =
  ## `--install-completion [SHELL]`.
  let shell = parseShell(value)
  if shell.isNone:
    return refuse(
      ~"no completion for '{value}' (the shells are {shellNames().join(\", \")})"
    )
  p.install = shell
  fine

proc completeThemes(g: Globals, typed: string): seq[string] {.nimcall, raises: [].} =
  ## The themes whose names start with what is typed.
  themeNames(cacheDir()).filterIt(it.startsWith(typed))

func headSpec*(): Spec[Head] =
  ## The options every command takes, given before its name.
  Spec[Head](
    noYes: true,
    opts: @[
      custom(
        Head,
        ["--db"],
        "PATH",
        ~"the database file (default: `$NCH_DB`, or `nch/nch.db` in the user's data directory (see `nch --config`))",
        completion = Completion(kind: ckFile),
        body = (p.g.dbPath = some(value); fine),
      ),
      custom(
        Head,
        ["--user"],
        "NAME",
        ~"whose data to work with (default: `$NCH_USER`, or the default user)",
        completion = completesFrom(completeUsers),
        body = (p.g.user = some(value); fine),
      ),
      customFlag(
        Head,
        ["--offline"],
        ~"do not use the network (already cached data are used where possible)",
        body = (p.g.offline = true; fine),
      ),
      custom(
        Head,
        ["--theme"],
        "NAME",
        ~"text styling: the theme in the file `NAME.theme` of `nch/system/themes/` in the cache directory (see `nch --config`) (default: `$NCH_THEME`, or the link `.current` there, or light or dark from `$COLORFGBG`, or dark)",
        completion = completesFrom(completeThemes),
        body = (p.theme = some(value); fine),
      ),
      custom(
        Head,
        ["--drop-on-tie"],
        "SIDE",
        ~"where the theme's rules give a property equally, as `<select <code ...>>` when both give the colour and there is no rule `select+code`, which style is dropped, so that the other decides: `inner` or `outer` (default: inner; each such tie is logged once, see `nch log`)",
        completion = Completion(kind: ckWords, words: @["inner", "outer"]),
        body = takeDrop(p, value),
      ),
      optionalValue(
        Head,
        ["--install-completion"],
        "SHELL",
        ~"write the script for shell completion at the appropriate location (default: bash); run once to install, then start a new shell",
        completion = Completion(kind: ckWords, words: shellNames()),
        body = takeShell(p, value),
      ),
      flag(Head, ["--version"], version, ~"show the version and git commit built"),
      flag(
        Head,
        ["--config"],
        config,
        ~"show the current settings and related environment variables, with descriptions",
      ),
      helpFlag(Head),
    ],
  )

proc usageText*(room: Room): seq[Line] =
  ## The usage: the options every command takes, and the commands.
  usageOf(
    "usage: nch " & hoDbAndUser.headText &
      " [--offline] [--theme NAME] [--drop-on-tie SIDE] COMMAND [ARGS]",
    room,
    options = headSpec().docs,
    notes = @[~"for help on a specific command: `nch COMMAND --help`"],
    sections = @[("commands", optionLines(commandDocs(allCommands), room))],
  )

proc withRegistry*(g: Globals): Globals =
  ## `g` with what the whole program has: the extensions, the access model and the names of the commands of the registry.
  result = g
  result.extensions = registry.extensions
  result.access = allAccess
  result.commandNames = allCommands.mapIt(it.name)

proc runNch*(args: seq[string]): int {.raises: [].} =
  ## `nch ARGS`: the exit status.
  if args.len > 0 and args[0] == inflateFlag:
    # (a child of the downloads: see zipchild.nim)
    return inflateChildMain(args[1 ..^ 1])
  if args.len > 0 and args[0] == completeFlag:
    # (the shell asking what may be typed next.  The options before the command that are already typed say which database
    # and user the values come from; if they are incomplete or wrong, what was read before the fault stands.  Offline and
    # read-only, whatever was typed: completion changes nothing and uses no network.  See completion.nim)
    let line = args[1 ..^ 1]
    var before = Head(g: Globals(fragments: allFragments))
    var next = 0
    discard parseLeading(line[0 ..< max(0, line.high)], headSpec(), before, next)
    var g = before.g.withRegistry
    g.offline = true
    g.readOnly = true
    return completeMain(headSpec().docs, allCommands, g, line)
  var head = Head(g: Globals(fragments: allFragments))
  var i = 0
  let why = parseLeading(args, headSpec(), head, i)
  # (the theme and the colours first, so that everything said is in them, even a bad command line)
  var g = head.g.withRegistry
  g.terminal = [isatty(stdout), isatty(stderr)]
  g.colour = [canColourStdout(), canColour()]
  g.width = [some(helpWidth(stdout)), some(helpWidth(stderr))]
  let chosen = loadTheme(cacheDir(), head.theme)
  g.theme = chosen.theme
  g.theme.dropOnTie = head.dropOnTie
  g.ties = TieLog()
  if chosen.warning.isSome:
    g.warn chosen.warning.get
  if why.isSome:
    return usageError(g, "nch", usageText(g.room(osErr)), why.get)
  if head.help:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  if head.version:
    g.show(osOut, plain(versionString))
    return exitOk
  if head.config:
    g.showAll osOut, configLines(g, g.room(osOut), allCommands.mapIt(it.name))
    return exitOk
  if head.install.isSome:
    return installMain(g, head.install.get)
  if i >= args.len:
    g.showAll osErr, usageText(g.room(osErr))
    return exitUsage
  let rest = args[i + 1 .. ^1]
  let name = args[i]
  let provided = allCommands.filterIt(it.name == name)
  if provided.len == 0:
    return usageError(g, "nch", usageText(g.room(osErr)), ~"unknown command {name}")
  let unread = provided[0].unread(head.g.dbPath.isSome, head.g.user.isSome)
  if unread.isSome:
    return usageError(
      g,
      "nch " & name,
      @[],
      ~"`{unread.get}` has no part in this command (see `nch {name} -h`)",
    )
  g.leading = args[0 ..< i]
  if name != "log": # (reading the log is not logged)
    let path = envLogPath()
    if path.isSome:
      g.log = openLog(path.get)
      if g.log.problem.isSome:
        g.warn ~"{g.log.problem.get} (continuing without a log)"
  g.log.log(lvInfo, name, leRun, fmt"[{nchCommit}] {rest.join("" "")}")
  if chosen.warning.isSome:
    g.log.log(lvWarn, name, leTheme, chosen.warning.get)
  result = provided[0].run(g, rest)
  for tie in g.ties.found:
    g.log.log(lvWarn, name, leTheme, tie)
  g.log.log(lvInfo, name, leExit, $result)
  g.log.close()

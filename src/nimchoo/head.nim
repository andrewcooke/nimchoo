## What `nch` does with its command line (`src/nch.nim` is only `quit runNch(...)`, so that this can be tested): a thin
## dispatcher.  Each command is declared by the package that provides it (in its `package.nim`: its name, a summary and
## `run(globals, args): int`; see core/globals.nim for the exit codes), and the generated registry lists them all.
## Options that every command can use (which database, which user) come before the command name and are parsed here.
## With no command, `nch` runs what one package provides for that (`registry.alone`: the summary).

import std/[algorithm, options, os, sequtils, sets, strformat, strutils, terminal]
import ./[completion, introspect, registry, settings]
import ./core/[globals, logfile, manifest, theme]
import ./core/registry as packageRegistry
import ./pkg/library/args/[args, usage]
import ./pkg/library/ui/[laidout, live, pager, units]
import ./pkg/library/version/version
import ./pkg/library/zip/zipchild
import ./pkg/resource/cache/cache
import ./pkg/resource/db/[given, importing, store]
import ./pkg/resource/themes/choose
import ./pkg/spine/user/completion as userCompletion

{.push raises: [].}

const allCommands* = (registry.commands & @[packagesCommand]).sortedByIt(it.name)
  ## the commands of the packages, and those `nch` provides itself

type Head* = object ## The options before the command name.
  g: Globals
  help, version, config: bool
  theme: Option[string] ## `--theme`
  noStyle: bool ## `--no-style`
  wait: bool ## `--wait`
  install: Option[Shell] ## `--install-completion`

func takeWindow(p: var Head, choice: WindowChoice): Problem =
  ## `--window` or `--no-window`: one of them, as they say opposite things.
  if p.g.window notin [wcDefault, choice]:
    return refuse(~"`--window` and `--no-window` say opposite things")
  p.g.window = choice
  fine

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
        ["--no-network"],
        ~"do not use the network (already cached data are used where possible)",
        body = (p.g.offline = true; fine),
      ),
      flag(
        Head,
        ["--wait"],
        wait,
        ~"if an import is running, wait for it to finish and then run (without this, `nch` says so and ends)",
      ),
      customFlag(
        Head,
        ["-w", "--window"],
        ~"show a result that does not fit the terminal in the window that the keys move, when the output and the input are terminals (`nch` alone does unless `--no-window`)",
        body = takeWindow(p, wcWindow),
      ),
      customFlag(
        Head,
        ["--no-window"],
        ~"print a result whole, never in the window (every command but `nch` alone does unless `--window`; and so does any when the output or the input is not a terminal)",
        body = takeWindow(p, wcNoWindow),
      ),
      customFlag(
        Head,
        ["--no-style"],
        ~"write every line as the markup that styles it (`\\<em title\\>`), each style by name, laid out as in colour (a table's gaps in `\\<fill ...\\>`, every other row in `\\<alt ...\\>`): to see which style is which, as a theme is written",
        body = (p.noStyle = true; fine),
      ),
      custom(
        Head,
        [themeOption],
        "NAME",
        ~"text styling: the theme in the file `NAME.theme` of `nch/system/themes/` in the cache directory (see `nch --config`) (default: `$NCH_THEME`, or the link `.current` there, or light or dark from `$COLORFGBG`, or dark)",
        completion = completesFrom(completeThemes),
        body = (p.theme = some(value); fine),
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

proc usageText*(g: Globals, room: Room): seq[Line] =
  ## The usage: the options every command takes, what `nch` alone does, and the commands.
  usageOf(
    "usage: nch " & hoDbAndUser.headText &
      " [--no-network] [--wait] [-w | --no-window] [--no-style] [--theme NAME] [COMMAND [ARGS]]",
    room,
    options = headSpec().docs,
    notes = alone.intro & @[~"for help on a specific command: `nch COMMAND --help`"],
    sections =
      @[("commands", optionLines(commandDocs(allCommands), room))] &
      alone.tables.mapIt((it.name, it.lines(g, room))),
  )

proc withRegistry*(g: Globals): Globals =
  ## `g` with what the whole program has: the extensions, the access model and the names of the commands of the
  ## registry.
  result = g
  result.extensions = registry.extensions
  result.access = allAccess
  result.commandNames = allCommands.mapIt(it.name)

proc repeatSettings(g: Globals, name: string, telling: bool) =
  ## Run the script of what was given by hand (`db/given`), its commands one by one, each whether or not another failed.
  ## `telling`: say what could not be done, and how much is about what is not in the database.
  let path = resolveDbPath(g.dbPath)
  var waiting = 0
  var commands: seq[Setting]
  try:
    commands = commandsOf(path)
  except IOError as e:
    if telling:
      g.warn ~"what was given by hand could not be read from <file {scriptPath(path)}>: {e.msg}"
    return
  for words in commands:
    var head = Head(g: g)
    head.g.repeating = Repeating()
    head.g.log = nil # (nothing is given now: it is only given again)
    head.g.terminal = [false, false]
    head.g.width = [some(unbounded), some(unbounded)] # (what it says is one line)
    var i = 0
    let why = parseLeading(words, headSpec(), head, i)
    let provided = allCommands.filterIt(i < words.len and it.name == words[i])
    var problem: Line
    if why.isSome:
      problem = why.get
    elif provided.len == 0:
      problem = ~"there is no such command"
    elif provided[0].run(head.g, words[i + 1 .. ^1]) != exitOk:
      let said = head.g.repeating.said.filterIt(it.anyIt(styleName"bad" in it.styles))
      problem = (if said.len > 0: plain(said[0].plainText) else: ~"it failed")
    if head.g.repeating.notThere > 0:
      inc waiting
    if telling and problem.len > 0:
      g.warn ~"a setting could not be given again, `nch {words.join(\" \")}`: " & problem &
        ~" (see <file {scriptPath(path)}>)"
  g.log.log(
    lvInfo, name, leNote, fmt"{commands.len} settings given again, {waiting} waiting"
  )
  if telling and waiting > 0:
    let settings =
      counted(waiting, "setting given by hand waits", "settings given by hand wait")
    g.tell(
      osOut,
      ~"{settings} for rides or climbs that are not imported (kept in <file {scriptPath(path)}>)",
    )

proc runNch*(args: seq[string]): int {.raises: [].} =
  ## `nch ARGS`: the exit status.
  if args.len > 0 and args[0] == inflateFlag:
    # (a child of the downloads: see zipchild.nim)
    return inflateChildMain(args[1 ..^ 1])
  if args.len > 0 and args[0] == completeFlag:
    # (the shell asking what may be typed next.  The options before the command that are already typed say which
    # database and user the values come from; if they are incomplete or wrong, what was read before the fault stands.
    # Offline and read-only, whatever was typed: completion changes nothing and uses no network.  See completion.nim)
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
  g.painting =
    if head.noStyle:
      [pnMarkup, pnMarkup]
    else:
      [
        (if canColourStdout(): pnColour else: pnPlain),
        (if canColour(): pnColour else: pnPlain),
      ]
  g.width = [some(helpWidth(stdout)), some(helpWidth(stderr))]
  let chosen = loadTheme(cacheDir(), head.theme)
  g.theme = chosen.theme
  g.ties = TieLog()
  if chosen.warning.isSome:
    if chosen.exits:
      return failure(g, "nch", chosen.warning.get)
    g.warn chosen.warning.get
  if why.isSome:
    return usageError(g, "nch", usageText(g, g.room(osErr)), why.get)
  if head.help:
    g.showAll osOut, usageText(g, g.room(osOut))
    return exitOk
  if head.version:
    g.show(osOut, plain(versionString))
    return exitOk
  if head.config:
    let config = configOf(g, allCommands.mapIt(it.name))
    g.showText(
      proc(room: Room): Laid =
        laidOf(config, room),
      none(Line),
    )
    return exitOk
  if head.install.isSome:
    return installMain(g, head.install.get)
  let bare = i >= args.len # (no command: the summary)
  let rest = (if bare: @[] else: args[i + 1 .. ^1])
  let name = (if bare: "nch" else: args[i])
  let provided = allCommands.filterIt(it.name == name)
  if not bare:
    if provided.len == 0:
      return
        usageError(g, "nch", usageText(g, g.room(osErr)), ~"unknown command {name}")
    let unread = provided[0].unread(head.g.dbPath.isSome, head.g.user.isSome)
    if unread.isSome:
      return usageError(
        g,
        "nch " & name,
        @[],
        ~"`{unread.get}` has no part in this command (see `nch {name} -h`)",
      )
  let usage = rest.anyIt(it in ["-h", "--help"])
  let imports = not bare and not usage and provided[0].settings
  var importing = none(Importing)
  defer:
    if importing.isSome:
      importing.get.finish()
  if not usage:
    # (every command, whether or not it reads the database, but not the usage of one.  An import says that it runs
    # before it does anything, so that no other command finds a database that it has only begun)
    let path = resolveDbPath(head.g.dbPath)
    proc free(): bool =
      if imports:
        importing = startImport(path)
        importing.isSome
      else:
        not importRunning(path)

    if not free():
      if not head.wait:
        return failure(g, "nch", importRunningText)
      g.warn importWaitText
      # (it looks again and again: to be woken by the system it would have to take the lock, and others would see that
      # as an import)
      while not free():
        sleep(200)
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
  result =
    if bare:
      alone.run(g)
    elif imports:
      repeatSettings(g, name, telling = false)
      let status = provided[0].run(g, rest)
      if status != exitUsage:
        repeatSettings(g, name, telling = true)
      status
    else:
      provided[0].run(g, rest)
  for tie in g.ties.found:
    g.log.log(lvWarn, name, leTheme, tie)
  g.log.log(lvInfo, name, leExit, $result)

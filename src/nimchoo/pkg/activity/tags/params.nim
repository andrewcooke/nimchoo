## The command line of `nch tags`, parsed.  Pure.
##
## It follows the steps of `nch activities`, with tags in place of activities: start with the tags of all your
## activities; with `--within` keep those of the selected ones; with `--starts` those of the activities that started
## then; with `--names` keep those matching; then act on the result (`--delete` removes those tags, `--rename NEW`
## renames the one tag found, `--add TAG...` adds tags to the activities that have the tags found), and show it.  With
## no criteria the result is the tags of the selection; `--all` keeps everything.

import std/[options, times]
import ../../library/args/args
import ../../library/ui/clockspans
import ../../spine/importer/starts
import ./tag

{.push raises: [].}

type
  ScopeKind* = enum
    tsSelection ## no criteria: the tags of the selected activities
    tsAll ## --all: the tags of all the activities
    tsMatching
      ## --names, --starts: the tags matching any pattern, of all the activities (or those that started then) or
      ## (--within) of the selected ones

  TagScope* = object ## Which tags (and so which activities) the command is about.
    case kind*: ScopeKind
    of tsSelection, tsAll:
      discard
    of tsMatching:
      patterns*: seq[TagPattern] ## none: whatever the tag (`starts` is given)
      starts*: seq[ClockSpan] ## `--starts`: of the activities that started then
      clock*: Clock
      within*: bool

  ActionKind* = enum
    taList
    taAdd
    taDelete
    taRename

  TagAction* = object
    case kind*: ActionKind
    of taList, taDelete:
      discard
    of taAdd:
      tags*: seq[Tag]
        ## added to the activities that have the tags of the scope (the selected ones, with no criteria)
    of taRename:
      old*, new*: Tag ## the one tag found (`--names` an exact tag), and its new name

  Params* = object
    scope*: TagScope
    action*: TagAction

  TagMode = enum ## the modes of `nch tags`, in the order of `tagModes`
    tmList
    tmAdd
    tmDelete
    tmRename

  Raw = object ## what the options fill in
    help, all, within, delete: bool
    names: seq[TagPattern]
    starts: seq[ClockSpan]
    clock: Clock
    add: seq[Tag]
    rename: Option[Tag]

proc takeNames(p: var Raw, name: string, values: seq[string]): Problem {.nimcall.} =
  for v in values:
    let r = parsePattern(v)
    if r.problem.isSome:
      return refuse(~"`{name}`: {r.problem.get}")
    p.names.add r.pattern.get
  fine

proc takeStarts(p: var Raw, name: string, values: seq[string]): Problem {.nimcall.} =
  readStarts(name, values, p.starts)

proc takeAdd(p: var Raw, name: string, values: seq[string]): Problem {.nimcall.} =
  for v in values:
    let r = parseTag(v)
    if r.problem.isSome:
      return refuse(~"`{name}`: {r.problem.get}")
    p.add.add r.tag.get
  fine

func tagModes(): seq[Mode] =
  ## The modes, one for each `TagMode`.
  @[
    tmList: mode("[SCOPE]", ~"the tags found (with no SCOPE, those of the selection)"),
    tmAdd: mode("[SCOPE] --add TAG...", ~"add tags to the activities that have them"),
    tmDelete: mode("[SCOPE] --delete", ~"remove the tags found"),
    tmRename: mode(
      "--names PATTERN... [--starts TIME...] [--within] --rename NEW",
      ~"rename the one tag found",
    ),
  ]

func tagSpec*(): Spec[Raw] =
  ## The options of `nch tags`, in the order the usage lists them, and its modes.
  Spec[Raw](
    modes: tagModes(),
    pieces: @[
      piece(
        "SCOPE",
        "--all | --names PATTERN... [--starts TIME...] [--within] | --starts TIME... [--within]",
        ~"`--all`, `--names` or `--starts`",
      )
    ],
    opts: @[
      flag(
        Raw, ["--all"], all, ~"the tags of all your activities, not just the selection"
      ),
      listOption[Raw](
        ["--names"],
        takeNames,
        "PATTERN...",
        ~"only the tags matching any of the patterns, whatever the case or accents; `*` is anything: `--names 'bike:*'` (quoted, or the shell reads the `*`).  A criterion: it looks at all your activities",
      ),
      listOption[Raw](
        ["--starts"],
        takeStarts,
        "TIME...",
        ~"only the tags of the activities that started at a TIME, as `nch activities --starts` reads it (`2025-11-03`)",
      ),
      flag(
        Raw,
        ["--within"],
        within,
        ~"`--names` and `--starts` look only at the tags of the selected activities",
      ),
      listOption[Raw](
        ["--add"],
        takeAdd,
        "TAG...",
        ~"add these tags to the activities that have the tags found (with no criteria, the selected activities; with `--all`, all of them)",
      ),
      flag(
        Raw,
        ["--delete"],
        delete,
        ~"remove the tags found from their activities (it asks first)",
      ),
      custom(
        Raw,
        ["--rename"],
        "NEW",
        ~"give the one tag found (`--names` with a whole tag, no `*`) the name NEW; where an activity has NEW already the two become one (it says so and asks)",
        body = (
          block:
            let r = parseTag(value)
            if r.problem.isSome:
              return refuse(~"`--rename`: {r.problem.get}")
            p.rename = r.tag
            fine
        ),
      ),
      helpFlag(Raw),
    ],
  )

func finish(mode: TagMode, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found (the modes say what goes together).
  let scope =
    if raw.all:
      TagScope(kind: tsAll)
    elif raw.names.len > 0 or raw.starts.len > 0:
      TagScope(
        kind: tsMatching,
        patterns: raw.names,
        starts: raw.starts,
        clock: raw.clock,
        within: raw.within,
      )
    else:
      TagScope(kind: tsSelection)
  let action =
    case mode
    of tmList:
      TagAction(kind: taList)
    of tmAdd:
      TagAction(kind: taAdd, tags: raw.add)
    of tmDelete:
      TagAction(kind: taDelete)
    of tmRename:
      if raw.names.len != 1 or '*' in $raw.names[0]:
        return problemWith[Params](
          ~"`--rename` renames one tag: name it whole with `--names` (`--names bike:uk --rename bike:hybrid`)"
        )
      TagAction(
        kind: taRename, old: parseTag($raw.names[0]).tag.get, new: raw.rename.get
      )
  parsedOk(Params(scope: scope, action: action))

proc parseArgs*(args: seq[string], zone: Timezone): Parsed[Params] =
  ## The command line, in one of the modes (`tagModes`); times are read in the zone.
  parseModes(args, tagSpec(), Raw(clock: clockOf(zone)), finish)

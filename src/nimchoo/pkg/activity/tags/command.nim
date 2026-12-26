## `nch tags`: the tags of the activities, and adding, removing and renaming them.  What it works on follows the steps in its
## usage (`params.nim`); the work is in `found.nim`.

import std/[options, sequtils, strformat, strutils, times]
import ../../../core/[ask, errors, globals, ids, line, logfile, tabular, unitfix]
import ../../library/args/[args, usage]
import ../../library/ui/[pager, units, vocabulary]
import ../../resource/db/given
import ../../spine/importer/keep
import ../../spine/user/session
import ../../registry/subject/steps
import ./[found, params, tag]

{.push raises: [].}

const commandName* = "tags" ## what the user types after `nch`
const headOptions* = hoDbAndUser
  ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch tags`, described (for tab completion).
  tagSpec().argsDoc

func intro(): seq[Line] =
  ## The introduction: the steps (numbered by `subject/steps`; tags' own words, as its `--all` and `--within` are about
  ## the activities' tags, not a selection of tags).
  @[
    ~"show the tags of your activities, with how many have each; add, remove and rename them.  what it works on is found in these steps:"
  ] &
    stepLines(
      @[
        Step(line: ~"start with the tags of all your activities."),
        Step(
          key: "within",
          line: ~"if `--within`, keep only those of the selected activities.",
        ),
        Step(
          key: "starts",
          line: ~"if `--starts`, keep only those of the activities that started then.",
        ),
        Step(key: "names", line: ~"if `--names`, keep only the tags matching."),
        Step(
          line: ~"if `--delete`, remove those tags; if `--rename NEW`, rename the one tag found; if `--add TAG...`, add the tags to the activities that have the tags found."
        ),
        Step(line: ~"display the result: each tag with how many activities have it."),
      ],
      @[
        ~"if no criteria are given, steps #within# to #names# are skipped and the tags of the current selection are used (with `--add`, the selected activities).  `--all` is the criterion that keeps everything.",
        ~"a tag is kept in lower case, without accents, however it is written: `--add Bike:Montaña` adds `bike:montana`.",
        ~"to work on chosen activities, choose them with `nch activities` first: `nch activities --names toyo --select`, then `nch tags --add hard`.  an import gives each activity its sport as a tag (`sport:cycling:road`), and the tags of a template in its path (`nch import -h`).",
      ],
    )

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction and the options, wrapped to the room.
  usageOf(commandName, headOptions, tagSpec().argsDoc, room, intro())

func whatOf(scope: TagScope): string =
  ## What the scope is, said in a message.
  case scope.kind
  of tsSelection:
    "the selected activities"
  of tsAll:
    "all your activities"
  of tsMatching:
    (if scope.within: "the selected activities" else: "your activities")

func listed(rows: seq[tuple[tag: string, n: int]], total: int, room: Room): Tabled =
  ## The tags as a table (each in `tag`; none if there are none), with the last line.
  var table = grid(@["tag", "activities"])
  for r in rows:
    table.rows.add row(@[~"<tag {r.tag}>", plain(count(r.n))])
  Tabled(
    table:
      if rows.len == 0:
        Ruled()
      else:
        ruledRows(table, room),
    last: some(doneLine(listDone(rows.len, some(total), "tag", "tags"))),
  )

proc keepTagged(
    g: Globals, st: Session, tag: string, given, taken: seq[ActivityId]
) {.raises: [StoreError].} =
  ## The lines of the script of settings (`db/given`) for a tag given to some activities or taken from some.  An import gives
  ## tags too, so there are two: whom it is given to and whom it is taken from, by hand; what undoes the one is
  ## not written in the other.
  proc move(ids: seq[ActivityId], into, outOf: Setting) {.raises: [StoreError].} =
    let starts = startsOf(st, ids)
    var undone: seq[string]
    for s in starts:
      if g.keeps(st.path, outOf, s):
        undone.add s
    g.keepAmong(st.path, outOf, add = @[], drop = undone)
    g.keepAmong(st.path, into, add = starts.filterIt(it notin undone), drop = @[])

  let add = st.ofUser(@[commandName, "--add", tag, "--starts"])
  let delete = st.ofUser(@[commandName, "--names", tag, "--delete", "-y", "--starts"])
  if given.len > 0:
    move(given, into = add, outOf = delete)
  if taken.len > 0:
    move(taken, into = delete, outOf = add)

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch tags ARGS`; returns the exit status.
  let parsed = parseArgs(args, local())
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch tags", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch tags", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  try:
    let st = openSession(g)
    defer:
      st.close()
    if p.scope.kind == tsMatching:
      g.tellMissing(st, p.scope.starts, p.scope.clock)
    if p.scope.kind == tsSelection and st.activityCount(p.scope) == 0:
      g.warn ~"nothing is selected: `nch activities CRITERIA --select` chooses activities, or give `--names`, `--starts` or `--all`"
      return exitOk
    case p.action.kind
    of taList:
      discard
    of taAdd:
      var new: seq[(string, seq[ActivityId])]
      for t in p.action.tags:
        new.add ($t, st.without(p.scope, t))
      let r = st.addTo(p.scope, p.action.tags)
      for (tag, ids) in new:
        g.keepTagged(st, tag, given = ids, taken = @[])
      let tags = p.action.tags.mapIt($it).join(" ")
      let n = counted(r.activities, "activity", "activities")
      let said = fmt"added {tags} to {n} ({count(r.added)} new)"
      g.log.log(lvInfo, commandName, leSaved, said)
      g.done(~"{said}")
    of taDelete:
      let found = st.counts(p.scope)
      if found.len == 0:
        g.warn ~"no tag is found: nothing to delete"
        return exitOk
      var removed = 0
      for f in found:
        removed += f.n
      let names = found.mapIt(it.tag).join(" ")
      let what =
        fmt"{counted(removed, ""tag"", ""tags"")} ({names}) from {whatOf(p.scope)}"
      let refused = askDelete(g, what, parsed.yOrN)
      if refused.isSome:
        return refused.get
      let had = st.taggedIn(p.scope)
      let n = st.remove(p.scope)
      for f in found:
        g.keepTagged(
          st, f.tag, given = @[], taken = had.filterIt(it.tag == f.tag).mapIt(it.id)
        )
      g.log.log(lvInfo, commandName, leDeleted, fmt"{n} tags ({names})")
      sayDeleted(g, fmt"deleted {what}")
      return exitOk
    of taRename:
      let old = $p.action.old
      let new = $p.action.new
      let merged = st.merges(p.scope, p.action.new)
      if merged > 0:
        let these = counted(merged, "activity has", "activities have")
        if not ask(
          g,
          @[
            warnLine(~"{these} {new} already: there the two become one"),
            ~"rename {old} to {new}?",
          ],
          true,
          parsed.yOrN,
        ):
          return refused(g, ~"nothing renamed")
      if new != old:
        let had = st.taggedIn(p.scope).mapIt(it.id)
        let lacked = st.without(p.scope, p.action.new)
        g.keepTagged(st, old, given = @[], taken = had)
        g.keepTagged(st, new, given = lacked, taken = @[])
      let n = st.rename(p.scope, p.action.new)
      let said =
        fmt"renamed {old} to {new} on {counted(n, ""activity"", ""activities"")}"
      g.log.log(lvInfo, commandName, leSaved, said)
      g.done(~"{said}")
    # what is shown is the result: after a rename, the tag under its new name
    let shown =
      case p.action.kind
      of taRename:
        TagScope(
          kind: tsMatching,
          patterns: @[parsePattern($p.action.new).pattern.get],
          starts: p.scope.starts,
          clock: p.scope.clock,
          within: p.scope.within,
        )
      of taList, taAdd, taDelete:
        p.scope
    let total = st.counts(TagScope(kind: tsAll)).len
    g.showTabled(listed(st.counts(shown), total, g.room(osOut).boundless))
    exitOk
  except StoreError as e:
    failure(g, "nch tags", e.msg)

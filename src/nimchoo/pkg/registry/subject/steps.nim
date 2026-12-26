## The steps of a search of a subject's things that involve its selection, written once for every subject (activities,
## climbs): the options `--all`, `--select`, `--also` and `--within`, the rules between them, where the search looks,
## and the usage's list of the steps.  Each command gives its list as `Step`s, its criteria between the shared ones (and
## `near`'s place-name steps), and `stepLines` numbers them and fills in the references between them (`#key#`), so a
## step is added without counting again.

import std/[sequtils, strformat, strutils]
import ../../../core/[line, markup]
import ../../library/args/args

{.push raises: [].}

type
  Among* = enum
    ## Where a search looks.
    amEvery ## every one of them (a search looks at every one unless told otherwise)
    amSelection
      ## --within: only the selection (the "and" of a search with the one before)

  Steps* = object
    ## What the options of the steps say, as they are read.  A command's parse state holds one, called `steps`
    ## (`stepOptions` sets it); what a command acts on is the `Search` made of it (`searchOf`).
    all*: bool ## every one, not the selection
    select*: bool ## what is listed becomes the selection
    also*: bool ## the selection is added to what the criteria find
    within*: bool ## only the selection is searched

  Words* = object ## How a subject's things are named in the help and the messages.
    things*: string ## "activities"
    every*: string ## "every activity"
    selection*: string
      ## the name of its selection, with no article: "selection", "climbs selection"

  SearchKind* = enum
    seSelection
      ## no criteria and no `--all`: the selection itself (the steps are skipped)
    seAll ## `--all`: every one
    seFound ## what the criteria find

  Search* = object
    ## What the steps ask for, parsed: the one form every subject's command acts on.
    select*: bool
      ## `--select`: what is listed becomes the selection (with the selection itself, `--sort`: it keeps that order)
    case kind*: SearchKind
    of seSelection, seAll:
      discard
    of seFound:
      among*: Among ## `--within`: only the selection is searched
      also*: bool ## `--also`: the selection is added to what is found

func searchOf*(s: Steps, criteria: bool): Search =
  ## What the options of the steps ask for, given whether there are criteria.  (The modes have refused what does not go
  ## together: `--all` with `--within` or `--also`, `--select` with neither criteria nor `--all` nor `--sort`.)
  if s.all:
    Search(kind: seAll, select: s.select)
  elif criteria:
    Search(
      kind: seFound,
      select: s.select,
      among: (if s.within: amSelection else: amEvery),
      also: s.also,
    )
  else:
    doAssert not (s.within or s.also), "the modes refuse them with no criteria"
    Search(kind: seSelection, select: s.select)

func `==`*(a, b: Search): bool =
  ## The same search (a variant has no `==` of its own).
  if a.kind != b.kind or a.select != b.select:
    return false
  case a.kind
  of seSelection, seAll:
    true
  of seFound:
    a.among == b.among and a.also == b.also

func searchedAmong*(s: Search): Among =
  ## Where the search looks: every one unless `--within` (and the selection itself is not searched).
  if s.kind == seFound: s.among else: amEvery

func addsSelection*(s: Search): bool =
  ## Whether the selection is added to what is found (`--also`).
  s.kind == seFound and s.also

func isSelection*(s: Search): bool =
  ## Whether what is listed is the selection afterwards: the selection itself, or what `--select` made it.
  s.kind == seSelection or s.select

func nothingToSelect*(w: Words): Line =
  ## The failure of a search with `--select` that finds nothing: what was selected is worth more than an empty
  ## selection.
  ~"no {w.things} are found, so the {w.selection} stays as it was"

func allHelp(w: Words): Line =
  ~"{w.every}, not just the {w.selection}"

func selectHelp(w: Words): Line =
  ~"what is listed becomes the {w.selection}, in place of the one there was, in its order (the last of the steps above; needs criteria, `--all` or `--sort`: with `--sort` alone the {w.selection} is kept in that order).  If nothing is found the {w.selection} stays as it was, and the command fails"

func alsoHelp(w: Words): Line =
  ~"add the {w.selection} to what the criteria find (after the filters and any limits): with `--select`, they are added to it"

func withinHelp(w: Words): Line =
  ~"search only the {w.selection} (before any filter): with `--select`, it is narrowed to what is found"

template stepOptions*(P: typedesc, w: Words): seq[Opt[P]] =
  ## The options of the steps, for the parse state `P` (which has a field `steps: Steps`).
  @[
    customFlag(P, ["--all"], allHelp(w), body = (p.steps.all = true; fine)),
    customFlag(P, ["--select"], selectHelp(w), body = (p.steps.select = true; fine)),
    customFlag(P, ["--also"], alsoHelp(w), body = (p.steps.also = true; fine)),
    customFlag(P, ["--within"], withinHelp(w), body = (p.steps.within = true; fine)),
  ]

type Step* = object
  ## A step of a usage's list (`stepLines`): its text, and the steps done inside it (numbered on, indented under it).
  key*: string
    ## how other lines refer to it: `#key#` in a text is the step's number ("steps #filters# to #latest# leave"); "" if
    ## none
  line*: Line
  inner*: seq[Step]

func numbered(
    steps: seq[Step],
    depth: int,
    n: var int,
    lines: var seq[Line],
    refs: var seq[(string, int)],
) =
  for st in steps:
    inc n
    if st.key.len > 0:
      refs.add (st.key, n)
    lines.add plain(spaces(3 * depth) & $n & ". ") & st.line
    numbered(st.inner, depth + 1, n, lines, refs)

func referred(line: Line, refs: seq[(string, int)]): Line =
  ## The line with each `#key#` replaced by the number of that step.
  result = line
  for span in result.mitems:
    for (key, n) in refs:
      span.text = span.text.replace("#" & key & "#", $n)
    doAssert '#' notin span.text,
      "a step referred to that is not in the list: " & span.text

func stepLines*(steps: seq[Step], after: seq[Line] = @[]): seq[Line] =
  ## The lines of the usage that say the steps: each numbered (those inside one indented under it), then `after`; in
  ## both, `#key#` is the number of the step of that key.  So a step can be added without counting again.
  var n = 0
  var refs: seq[(string, int)]
  var lines: seq[Line]
  numbered(steps, 0, n, lines, refs)
  for l in lines & after:
    result.add l.referred(refs)

func leave*(inner: seq[Step]): string =
  ## "steps #a# to #b# leave", or "step #a# leaves": what the steps `inner` (the first and last with a key) are said to
  ## do together.
  doAssert inner.len > 0 and inner[0].key.len > 0 and inner[^1].key.len > 0
  if inner.len == 1:
    fmt"step #{inner[0].key}# leaves"
  else:
    fmt"steps #{inner[0].key}# to #{inner[^1].key}# leave"

func withinStep*(w: Words): Step =
  ## The step of `--within` (key `within`).
  Step(
    key: "within", line: ~"if `--within`, keep only those in the current {w.selection}."
  )

func alsoStep*(w: Words): Step =
  ## The step of `--also` (key `also`).
  Step(key: "also", line: ~"if `--also`, add the current {w.selection}.")

func selectStep*(w: Words): Step =
  ## The step of `--select`.
  Step(
    line: ~"if `--select`, replace the current {w.selection} with the result (if there is one)."
  )

func displayStep*(w: Words): Step =
  ## The last step.
  Step(line: ~"display the result (selected {w.things} are highlighted).")

func skippedLine*(w: Words): Line =
  ## What happens with no criteria (for `after`: the steps from `--within` to `--also` are skipped).
  ~"if no criteria are given, steps #within# to #also# are skipped and the current {w.selection} is used."

## The words commands use to say what happened, in the log and on the screen,
## and the style each one has everywhere.  One table, so that "failed" is
## bad and "advisory" a warning wherever they appear.
##
## An event is an enum value, so a command cannot log a word that is not here,
## and the `case` in `style` must cover every value, so a word without a style does
## not compile.  A new event is one new value here (and its style).

import std/options
import ../../../core/[line, logfile, markup]
import ./[style, units]
export logfile.parseEvent
export logfile.LogEvent

{.push raises: [].}

const selectedStyle* = styleName"select"
  ## the style of what is in the selection (a row of the table, a day of the calendar, a ride of the climbs), used for
  ## nothing else

type
  Tally* = object
    ## A count that follows a step's first one: "efforts 40", in `style` once above zero (`hide` at zero), and a note in
    ## brackets, in `hide`: "failed 5 (no activity 4, bad format 1)".
    label*: string
    n*: int
    style*: StyleName
    note*: Option[string] ## never empty

  Progress* = object
    ## How far a step has got, and what it has made: what `progressLine` writes, alike while it works and when it is done.
    doing*, did*: string
      ## what it does, as it works and once done: "finding climbs in", "found climbs in"
    n*, max*: int ## how many it has done, of how many: the first count
    one*, many*: string ## what it counts: "activity", "activities"
    style*: StyleName ## of `n`, once above zero: `good` (made), `bad` (deleted)
    tallies*: seq[Tally]
      ## the counts that follow, in their order, each shown even at zero (so the line keeps its shape)

func tally*(
    label: string, n: int, style = styleName"good", note = none(string)
): Tally =
  ## A count that follows a step's first one (see `Tally`).
  doAssert note.isNone or note.get.len > 0, "an empty note: none, not \"\""
  Tally(label: label, n: n, style: style, note: note)

func progress*(
    doing, did: string,
    n, max: int,
    one, many: string,
    tallies: seq[Tally] = @[],
    style = styleName"good",
): Progress =
  ## How far a step has got (see `Progress`).
  Progress(
    doing: doing,
    did: did,
    n: n,
    max: max,
    one: one,
    many: many,
    style: style,
    tallies: tallies,
  )

func shownAs(n: int, style: StyleName): StyleName =
  ## A count's style: its own once above zero, `hide` at zero.
  if n > 0:
    style
  else:
    styleName"hide"

func progressLine*(p: Progress, done: bool): Line =
  ## The one line of a step, as it works and (`done`, after "done: ") when it is done, one form for every step: "finding
  ## climbs in 14/40 activities · climbs 12 · efforts 122", "imported 1,124/1,125 files · duplicates 1 · failed 0".  The
  ## dots between the counts are in `hide`, so that a drawing without colour shows them.
  let verb = if done: p.did else: p.doing
  let total = counted(p.max, p.one, p.many)
  result = ~"{verb} <{shownAs(p.n, p.style)} {count(p.n)}>/{total}"
  for t in p.tallies:
    result.add ~"<hide  · ><{shownAs(t.n, t.style)} {t.label} {count(t.n)}>"
    if t.note.isSome:
      result.add ~"<hide  ({t.note.get})>"

func selectedIf*(selected: bool): seq[StyleName] =
  ## The styles round what may be in the selection (a row of a table: `tabular.Row.styles`): the selection's, or none.
  if selected:
    @[selectedStyle]
  else:
    @[]

func countSpan(n: int, selected: bool): Span =
  ## How many a list holds, for its last line ("done: 11 of 1,113 activities"): in the selection's style when what is
  ## listed is the selection.
  Span(text: count(n), styles: selectedIf(selected))

func listDone*(
    n: int, total: Option[int], one, many: string, selected = false, extra: Line = @[]
): Line =
  ## The last line of a list, after "done: " (`g.done`): "11 of 1,113 activities" (how many, of how many there are to
  ## choose from, if known), or "3 users"; the noun agrees with the last number said.  `extra` follows as it is (", 1,057.9km").
  ## One helper for every list, so that every list ends alike.
  let last = if total.isSome: total.get else: n
  let tail =
    if total.isSome:
      " of " & counted(last, one, many)
    else:
      " " & (if last == 1: one else: many)
  @[countSpan(n, selected), span(tail)] & extra

func style*(e: LogEvent): StyleName =
  ## How an event is shown: imported good, failed and deleted bad, advisory and theme a warning, duplicate, unchanged and the
  ## bookkeeping words hidden.
  case e
  of leImported, leSaved, leDownloaded:
    styleName"good"
  of leFailed, leDeleted, leDenied:
    styleName"bad"
  of leAdvisory, leTheme:
    styleName"warn"
  of leDuplicate, leUnchanged, leStart, leRun, leExit, leDone, leNote, leServed:
    styleName"hide"

func span*(text: string, e: LogEvent): Span =
  ## `text` in the style of the event.
  span(text, style(e))

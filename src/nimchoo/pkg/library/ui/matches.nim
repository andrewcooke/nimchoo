## The window's search.
##
## `/` looks for a text (`Search`) in all that the text would show with every section open: as it is typed the cursor goes to
## the first place that holds it, from where it was on, its section opened as far as it takes; `Enter` keeps it, and
## then `n` and `p` go to the next and the one before (round the ends) and Esc ends it; Esc while typing goes back to
## where it began.  The matches in sight are in `match`.  `/` and Enter with nothing typed looks for the last text
## again, in any text.  The status line says how many there are, and which the cursor is on.
##
## Pure.  What it needs of text and keys is in `search`.

import std/[options, sequtils]
import ../../../core/[keys, line]
import ./[bindings, laidout, search, window]

{.push raises: [].}

type
  Search* = object
    ## a text looked for in all of the text, the folded sections and the rows not selected too: a section that does not
    ## show a match is shown a step more until it does (`toMatch`).  Case and accents do not count.
    text*: string ## as typed
    typing*: bool ## it is being typed: each key of a character adds to it (`keyed`)
    start: View
      ## where the window was when it began: where it looks from as it is typed, and goes back to
    whole: Showing ## the text with every section showing all
    hits*: seq[Cursor] ## the places in it that hold the text, in order

  Seek = enum ## which match, from where the cursor is
    skHere ## the first from the cursor's place on
    skNext
    skPrevious

func placeIn*(s: Search, t: Folded, cursor: Option[Cursor]): Cursor =
  ## Where the cursor is in the text searched, every section open (its start: there is no cursor).
  if cursor.isSome:
    let line = s.whole.folded.sameLine(t, cursor.get.line)
    if line.isSome:
      return (line.get, cursor.get.column)

func lookedFor(s: Search, text: string, room: Room): Search =
  ## The search for `text`, its places found.
  result = s
  result.text = text
  result.hits = @[]
  let wanted = text.searchable
  if wanted.len == 0:
    return
  for k, places in s.whole.places:
    let line = s.whole.folded.lines[k].line.asDrawn(room.drawing)
    for column, place in places:
      if line.matchesIn(place, wanted).len > 0:
        result.hits.add (k, column)

func searching*(v: View, room: Room): Search =
  ## A search begun where the view is, its text to be typed.
  Search(
    typing: true, start: v, whole: wholeOf(v.showing.laid, v.showing.choices, room)
  )

func fitted*(s: Search, v: View, room: Room): Search =
  ## The search of the text laid out again: for a window resized, and as the view's tables are sorted now.
  result = s
  result.start = s.start.resized(room)
  result.whole = wholeOf(v.showing.laid, v.showing.choices, room)
  result = result.lookedFor(s.text, room)

func toMatch(v: View, s: Search, seek: Seek, room: Room): View =
  ## The cursor on a match, the window following: the first from its place on, the next or the one before, going round
  ## at the ends; its section shown a step more until it is there.  With no match, as it was.
  if s.hits.len == 0:
    return v
  let at = s.placeIn(v.showing.folded, v.cursor)
  let after = s.hits.filterIt(
    if seek == skNext:
      it > at
    else:
      it >= at
  )
  let before = s.hits.filterIt(it < at)
  let hit =
    case seek
    of skHere, skNext:
      (if after.len > 0: after[0] else: s.hits[0])
    of skPrevious:
      (if before.len > 0: before[^1] else: s.hits[^1])
  let whole {.cursor.} = s.whole.folded
  let shown = openedUntil(
    v.showing.laid,
    v.showing.choices,
    whole,
    hit.line,
    room,
    proc(t: Folded): Option[int] =
      t.sameLine(whole, hit.line),
  )
  doAssert shown.isSome, "a section showing all shows every line"
  result = v
  if shown.get.showing.choices != v.showing.choices:
    result.showing = shown.get.showing
  result.cursor = some((shown.get.line, hit.column))
  result.goal = none(int)
  result = result.followed(room).pushed(room).pointed(room)

func keyed*(
    s: Search, v: View, k: Key, last: string, room: Room
): tuple[search: Option[Search], view: View, done: bool] =
  ## The search being typed and the view after a key: the cursor on the first match from where the search began, as the
  ## text changes; Enter ends the typing, the cursor staying (with nothing typed, the text searched for `last` is looked
  ## for again, from the next place on); Esc goes back to where it began, as does Enter with no match.  `done`: the key
  ## did what it does; otherwise it ended the typing, and is one of the window's.
  let (what, text) = s.text.edited(k)
  case what
  of tyText:
    let now = s.lookedFor(text, room)
    (some(now), s.start.toMatch(now, skHere, room), true)
  of tyStay:
    (some(s), v, true)
  of tyCancel:
    (none(Search), s.start, true)
  of tyKeep, tyOther:
    let again = what == tyKeep and s.text.len == 0
    var now = (if again: s.lookedFor(last, room) else: s)
    now.typing = false
    if now.hits.len == 0:
      (none(Search), s.start, what == tyKeep)
    else:
      (
        some(now),
        (if again: s.start.toMatch(now, skNext, room) else: v),
        what == tyKeep,
      )

func matched*(v: View, s: Search, m: Move, room: Room): View =
  ## The cursor on the next match (`mvMatchNext`) or the one before.
  v.toMatch(s, (if m == mvMatchNext: skNext else: skPrevious), room)

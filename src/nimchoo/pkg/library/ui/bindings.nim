## The window's keys, each written once (`windowKeys`): what it is called, where it does something, what it does, and
## the move it makes.  What a key does (`moveOf`), the box that `?` shows (`keyhelp`) and the table in the usage of
## `nch` are made from it.  Pure.

import std/options
import ../../../core/keys

{.push raises: [].}

type
  Move* = enum
    mvStay ## nothing moves (an unknown key; a resized window: the page is drawn again)
    mvLineUp ## the window a line (`k`); the cursor pushed along by its edge
    mvLineDown
    mvCellUp
      ## the cursor to the row above (`↑`, a notch of the mouse's wheel), the window following it
    mvCellDown
    mvCellLeft ## the cursor a cell along the row (`←`)
    mvCellRight
    mvPageUp
    mvPageDown
    mvPageOrNext
      ## a page down; the end already shown, the next text (`browsing` decides which)
    mvTop
    mvEnd
    mvLeft
    mvRight
    mvNext ## the next text (the summary's next thing)
    mvPrevious
    mvFirst ## the first text
    mvLast
    mvHeaderNext ## the cursor to the next section's header
    mvHeaderPrevious
    mvEnter
      ## what the cursor's place does: a header, its section's next state (`Fold`); a thing's name, open it
    mvBack ## back to the text before (Esc, Backspace); at the first, quit
    mvSectionLess ## the cursor's section a step less (`-`): all, the selected, folded
    mvSectionMore ## the cursor's section a step more (`=`): folded, the selected, all
    mvShowLess ## every section a step less (`_`)
    mvShowMore ## every section a step more (`+`)
    mvSearch ## look for a text (`/`): what is typed next is it (`Search`)
    mvMatchNext
      ## the cursor to the next place the text searched for is in (`n`, while there is a search)
    mvMatchPrevious
    mvWider ## the picture over the page shows more round what it is of (`Z`)
    mvCloser ## and less again (`z`)
    mvKeys ## the keys, in a box over the page (`keyhelp`), until another closes it
    mvQuit

  Here* = enum ## what the window shows, or is doing, that some keys are for
    hrPages ## one text of several (the summary's things)
    hrSections ## a text in sections
    hrNames ## names to open
    hrSorts ## headings to sort a table by
    hrBack ## opened from another text
    hrSearch ## a search
    hrOverview ## a picture that is moved from its overview
    hrInset
      ## a picture over the page (`inset`), which `q` hides before it quits, and `Z` widens

  Part* = enum ## the keys that go together, in the order they are listed
    ptMove
    ptSections
    ptPages
    ptOwn ## where those of the text's own go, which it brings
    ptLook

  Press = tuple[key: Key, move: Move]

  Binding* = object
    part*: Part
    keys*: string ## as listed: "PgUp"
    does*: string
    needs*, without*: set[Here]
      ## where it is listed: with all of the one, and none of the other
    presses*: seq[Press]

const modes = {hrPages, hrSearch}
  ## what changes the move a key makes; the rest only says whether a key has anything to do there, where it is listed

func ch(c: char): Key =
  Key(kind: kkChar, c: c)

func arrow(kind: KeyKind, shift = false): Key =
  case kind
  of kkLeft, kkRight, kkUp, kkDown, kkPageUp, kkPageDown, kkHome, kkEnd:
    Key(kind: kind, shift: shift)
  of kkChar, kkBackTab, kkWheelUp, kkWheelDown, kkWheelLeft, kkWheelRight, kkOther,
      kkInterrupted, kkEnded:
    raiseAssert "a key that may be held with Shift"

func binding(
    part: Part,
    keys, does: string,
    presses: seq[Press],
    needs: set[Here] = {},
    without: set[Here] = {},
): Binding =
  Binding(
    part: part, keys: keys, does: does, needs: needs, without: without, presses: presses
  )

const
  sideways: seq[Press] = @[
    (ch('h'), mvLeft),
    (ch('l'), mvRight),
    (Key(kind: kkWheelLeft), mvLeft),
    (Key(kind: kkWheelRight), mvRight),
  ]
  shifted: seq[Press] =
    @[(arrow(kkRight, shift = true), mvNext), (arrow(kkLeft, shift = true), mvPrevious)]
  enter: seq[Press] = @[(ch('\r'), mvEnter), (ch('\n'), mvEnter)]
  back: seq[Press] = @[(ch('\e'), mvBack), (ch('\x7f'), mvBack), (ch('\b'), mvBack)]
  quit: seq[Press] = @[
    (ch('q'), mvQuit),
    (ch('Q'), mvQuit),
    (ch('\x03'), mvQuit),
    (Key(kind: kkEnded), mvQuit),
  ]

const windowKeys*: seq[Binding] = @[
  binding(
    ptMove,
    "↑ ↓ ← →",
    "move the cursor (the mouse's wheel: up, down)",
    @[
      (arrow(kkUp), mvCellUp),
      (arrow(kkDown), mvCellDown),
      (arrow(kkLeft), mvCellLeft),
      (arrow(kkRight), mvCellRight),
      (Key(kind: kkWheelUp), mvCellUp),
      (Key(kind: kkWheelDown), mvCellDown),
    ],
  ),
  binding(
    ptMove,
    "← →",
    "on the sparkline: the profile left, right",
    @[], # (a move of the cursor, which the text takes otherwise there)
    needs = {hrOverview},
  ),
  binding(
    ptMove,
    "k j",
    "the page up, down a line",
    @[(ch('k'), mvLineUp), (ch('j'), mvLineDown)],
  ),
  binding(ptMove, "h l", "the section left, right", sideways, needs = {hrSections}),
  binding(ptMove, "h l", "the page left, right", sideways, without = {hrSections}),
  binding(
    ptMove,
    "space PgDn",
    "a page down; space at the end: the next one",
    @[(ch(' '), mvPageOrNext), (arrow(kkPageDown), mvPageDown)],
    needs = {hrPages},
  ),
  binding(
    ptMove,
    "space PgDn",
    "a page down",
    @[(ch(' '), mvPageDown), (arrow(kkPageDown), mvPageDown)],
    without = {hrPages},
  ),
  binding(
    ptMove, "b PgUp", "a page up", @[(ch('b'), mvPageUp), (arrow(kkPageUp), mvPageUp)]
  ),
  binding(
    ptMove,
    "Home End, g G",
    "the top, the end",
    @[(arrow(kkHome), mvTop), (arrow(kkEnd), mvEnd), (ch('g'), mvTop), (ch('G'), mvEnd)],
  ),
  binding(
    ptSections,
    "Tab Shift-Tab",
    "the next section, the previous",
    @[(ch('\t'), mvHeaderNext), (Key(kind: kkBackTab), mvHeaderPrevious)],
    needs = {hrSections},
  ),
  binding(
    ptSections,
    "- =",
    "this section: less, more",
    @[(ch('-'), mvSectionLess), (ch('='), mvSectionMore)],
    needs = {hrSections},
  ),
  binding(
    ptSections,
    "_ +",
    "every section: less, more",
    @[(ch('_'), mvShowLess), (ch('+'), mvShowMore)],
    needs = {hrSections},
  ),
  binding(ptSections, "Enter", "open a name", enter, needs = {hrNames}),
  binding(ptSections, "Enter", "sort by a heading", enter, needs = {hrSorts}),
  binding(ptSections, "Enter", "fold a section", enter, needs = {hrSections}),
  binding(
    ptPages,
    "n p, Shift ← →",
    "the next one, the previous",
    @[(ch('n'), mvNext), (ch('p'), mvPrevious)] & shifted,
    needs = {hrPages},
    without = {hrSearch},
  ),
  binding(
    ptPages,
    "Shift ← →",
    "the next one, the previous",
    shifted,
    needs = {hrPages, hrSearch},
  ),
  binding(
    ptPages,
    "Shift Home End",
    "the first one, the last",
    @[(arrow(kkHome, shift = true), mvFirst), (arrow(kkEnd, shift = true), mvLast)],
    needs = {hrPages},
  ),
  binding(
    ptLook,
    "n p",
    "the next match, the previous",
    @[(ch('n'), mvMatchNext), (ch('p'), mvMatchPrevious)],
    needs = {hrSearch},
  ),
  binding(
    ptLook, "/", "search for another text", @[(ch('/'), mvSearch)], needs = {hrSearch}
  ),
  binding(
    ptLook,
    "/",
    "search, then n p for the matches",
    @[(ch('/'), mvSearch)],
    without = {hrSearch},
  ),
  binding(ptLook, "Esc", "end the search", back, needs = {hrSearch}),
  binding(ptLook, "Esc ⌫", "back", back, needs = {hrBack}, without = {hrSearch}),
  binding(ptLook, "?", "the keys", @[(ch('?'), mvKeys)]),
  binding(
    ptLook,
    "Z z",
    "the picture wider, closer again",
    @[(ch('Z'), mvWider), (ch('z'), mvCloser)],
    needs = {hrInset},
  ),
  binding(ptLook, "q", "hide the picture", quit, needs = {hrInset}),
  binding(ptLook, "q", "quit", quit, needs = {hrSearch}),
  binding(ptLook, "q", "quit", quit, needs = {hrBack}, without = {hrSearch}),
  binding(ptLook, "q Esc", "quit", quit & back, without = {hrBack, hrSearch}),
] ## in the order listed

func isIn*(b: Binding, here: set[Here]): bool =
  ## Whether the key has something to do there.
  b.needs <= here and b.without * here == {}

func same(a, b: Key): bool =
  if a.kind != b.kind:
    return false
  case a.kind
  of kkChar:
    a.c == b.c
  of kkLeft, kkRight, kkUp, kkDown, kkPageUp, kkPageDown, kkHome, kkEnd:
    a.shift == b.shift
  of kkBackTab, kkWheelUp, kkWheelDown, kkWheelLeft, kkWheelRight, kkOther,
      kkInterrupted, kkEnded:
    true

func pressed(k: Key, state: set[Here]): Option[Move] =
  for b in windowKeys:
    if b.needs * modes <= state and b.without * state == {}:
      for p in b.presses:
        if k.same(p.key):
          return some(p.move)

func moveOf*(k: Key, paging = false, searching = false): Move =
  ## What a key does (`paging`: through texts, where space goes on to the next once the end of one is shown;
  ## `searching`: with a search, whose matches `n` and `p` go to).  One held with Shift that means nothing so is the
  ## key.
  let state = (if paging: {hrPages} else: {}) + (if searching: {hrSearch}
  else: {})
  result = k.pressed(state).get(mvStay)
  if result == mvStay and
      k.kind in {kkLeft, kkRight, kkUp, kkDown, kkPageUp, kkPageDown, kkHome, kkEnd}:
    result = arrow(k.kind).pressed(state).get(mvStay)

## A text in the window as the keys change it (`Browsing`), without the terminal: what is on the page (`page`) and what
## a key does (`pressed`: the text goes on, does something of its own, or is left).  `pager.browse` draws the one and
## waits for the other.  Beside where the window is (`window.View`) there may be a search, the box of keys, a picture
## over the page, and something said in the status line's place.  Pure, but for the picture (`drawnIn`), which is read.

import std/[math, options]
import ../../../core/[keys, line, markup]
import ./[bindings, inset, keyhelp, laidout, matches, pages, window]

{.push raises: [].}

const
  widerBy = sqrt(2.0) ## how much wider each step makes a picture
  widest = 8 ## the most steps: 16 times

type
  Kept* = object ## what the window keeps from text to text
    sought*: string ## the last text searched for, which `/` and Enter looks for again
    inset*: Option[char]
      ## the key of the picture shown over every text that has it, until it is pressed again, or `q` (`inset`)

  Browsing* = object
    view*: View
    kept*: Kept
    wider: int
      ## how many steps (`widerBy`) the picture is wider than its own; 0 again when it is hidden, or of another thing
    around: Around
    search: Option[Search]
    keys: Option[int] ## the first line of the keys shown, over the page (`keyhelp`)
    said: Option[Line]
      ## what a key of the text's own did, in the status line's place until the next key

  Left* = object ## why the window left a text, and where it was on it
    move*: Move
      ## `mvQuit`; `mvBack` (a text opened from another: `Around.path`); `mvNext`, `mvPrevious`, `mvFirst` or `mvLast`
      ## (when paging, `Around.place`); `mvEnter`, a thing to open (`opening`)
    view*: View ## where the window was, to come back to (`browse`'s `resume`)
    opening*: Option[Opening] ## with `mvEnter`, what Enter opens

  NextKind* = enum
    nxStay ## it goes on
    nxAct ## a key of the text's own (`OwnKey.act`): it goes on, `saying` what that said
    nxLeave

  Next* = object ## what a key did
    state*: Browsing
    case kind*: NextKind
    of nxStay:
      discard
    of nxAct:
      act*: proc(): Line {.closure, raises: [].}
    of nxLeave:
      left*: Left

  Wanted* = tuple[inset: Inset, thing: Option[Thing], behind: Behind, wider: int]
    ## the picture asked for over the page, what of (none: the cursor's row names nothing it can draw), and what behind

  Shown* = object ## a picture, drawn
    wanted*: Wanted
    picture: Option[Picture]

func begun*(
    laid: LaidAs,
    folds: Choices,
    around: Around,
    kept: Kept,
    room: Room,
    resume = none(View),
    on = none(Thing),
): Browsing =
  ## The text at its top, the cursor at the first place in sight; or on the row of the thing `on` (`openedOn`); or where
  ## `resume` left it.
  let view =
    if resume.isSome:
      resume.get.resized(room)
    elif on.isSome:
      openedOn(laid, folds, on.get, room)
    else:
      opened(laid, folds, room)
  Browsing(view: view.stepped(mvStay, room), kept: kept, around: around)

func resized*(b: Browsing, room: Room): Browsing =
  ## In a window that is now of another size.
  result = b
  result.view = b.view.resized(room).stepped(mvStay, room)
  if b.search.isSome:
    result.search = some(b.search.get.fitted(result.view, room))

func saying*(b: Browsing, said: Line): Browsing =
  ## With this in the status line's place, until the next key.
  result = b
  result.said = some(said)

func pictured*(b: Browsing, room: Room): Option[Wanted] =
  ## The picture to be over the page; none: none is asked for, the text has none, or the window is too small.
  if room.insetSize.isSome:
    for i in b.around.insets:
      if b.kept.inset == some(i.key):
        return
          some((i, i.thingOf(b.view.pointing(room)), b.view.listed(i.context), b.wider))

func isSame*(a, b: Wanted): bool =
  ## Whether they are of the same thing, by the same key, over the same, as wide.
  a.inset.key == b.inset.key and a.thing == b.thing and a.behind == b.behind and
    a.wider == b.wider

proc drawnIn*(w: Wanted, room: Room): Shown =
  ## The picture drawn, for the room (one that `pictured` wanted it in).
  let box = room.insetSize.get
  result = Shown(wanted: w)
  if w.thing.isSome:
    result.picture = some(
      w.inset.draw(
        w.thing.get, w.behind, pow(widerBy, float(w.wider)), box.columns, box.rows
      )
    )

func help(b: Browsing, room: Room): Help =
  result = b.view.showing.helpOf(b.around, b.search.isSome)
  if b.pictured(room).isSome:
    result.here.incl hrInset

func page*(b: Browsing, picture: Option[Shown], room: Room): seq[Drawn] =
  ## The page, with the picture that is wanted there (`pictured`; none if none is).
  let v = b.view
  result = page(v.showing, v.at, b.around, room, v.cursor, b.search)
  if b.pictured(room).isSome and picture.isSome:
    result = result.insetOver(
      v.titleOf(room),
      picture.get.wanted.inset,
      picture.get.picture,
      v.pointing(room),
      room,
    )
  if b.said.isSome:
    result[^1] = b.said.get.asDrawn(room.drawing).truncated(room.columns)
  if b.keys.isSome:
    result = result.helped(b.help(room), b.keys.get, room)

func leaves(b: Browsing, m: Move): bool =
  ## Whether the move is to another text, and there is one that way.
  let place = b.around.place
  case m
  of mvQuit:
    true
  of mvEnter:
    b.view.opening.isSome
  of mvNext, mvLast:
    place.isSome and place.get.at + 1 < place.get.count
  of mvPrevious, mvFirst:
    place.isSome and place.get.at > 0
  else:
    false

func toggled(b: Browsing, inset: char, room: Room): Browsing =
  ## The picture of the key shown, or no more.
  result = b
  if b.kept.inset == some(inset):
    result.kept.inset = none(char)
  elif room.insetSize.isNone:
    result = b.saying(~"<warn the window is too small for it>")
  else:
    result.kept.inset = some(inset)

func answered(was: Browsing, key: Key, room: Room): Next =
  ## What the key does, whatever becomes of the picture (`pressed`).
  var b = was
  if key.kind == kkInterrupted: # (the window may be of another size: `resized`)
    return Next(kind: nxStay, state: b)
  b.said = none(Line)
  let ends = key.kind == kkEnded or (key.kind == kkChar and key.c == '\x03')
  if b.keys.isSome and not ends: # (any other key is the box's, `q` too)
    b.keys = b.keys.get.helpMoved(moveOf(key).linesDown(room), b.help(room), room)
    return Next(kind: nxStay, state: b)
  if b.search.isSome and b.search.get.typing:
    let after = b.search.get.keyed(b.view, key, b.kept.sought, room)
    b.search = after.search
    b.view = after.view.stepped(mvStay, room)
    if b.search.isSome and not b.search.get.typing:
      b.kept.sought = b.search.get.text
    if after.done:
      return Next(kind: nxStay, state: b)
  if key.kind == kkChar:
    for o in b.around.own:
      if o.key == key.c:
        return Next(kind: nxAct, state: b, act: o.act)
    for i in b.around.insets:
      if i.key == key.c:
        return Next(kind: nxStay, state: b.toggled(key.c, room))
  var m = settled(
    moveOf(key, b.around.place.isSome, b.search.isSome),
    b.view.at,
    b.view.showing.folded,
    room,
  )
  if m == mvQuit and not ends and b.pictured(room).isSome:
    # (what is over the page goes first, as the box of keys)
    b.kept.inset = none(char)
    return Next(kind: nxStay, state: b)
  if m == mvBack and b.search.isNone and b.around.path.len == 0:
    m = mvQuit
  if b.leaves(m) or m == mvBack and b.search.isNone:
    let opening = (if m == mvEnter: b.view.opening else: none(Opening))
    return
      Next(kind: nxLeave, state: b, left: Left(move: m, view: b.view, opening: opening))
  case m
  of mvKeys:
    b.keys = some(0)
  of mvWider, mvCloser:
    if b.pictured(room).isSome:
      b.wider = clamp(b.wider + (if m == mvWider: 1 else: -1), 0, widest)
  of mvSearch:
    b.search = some(b.view.searching(room))
  of mvMatchNext, mvMatchPrevious:
    b.view = b.view.matched(b.search.get, m, room)
  of mvBack:
    b.search = none(Search)
  else:
    b.view = b.view.stepped(m, room)
    if b.search.isSome and m == mvEnter:
      b.search = some(b.search.get.fitted(b.view, room)) # (a table sorted)
  b.view = b.view.stepped(mvStay, room)
  Next(kind: nxStay, state: b)

func pressed*(was: Browsing, key: Key, room: Room): Next =
  ## What the key does.
  result = was.answered(key, room)
  func thing(b: Browsing): Option[Option[Thing]] =
    b.pictured(room).map(
      func (w: Wanted): Option[Thing] =
        w.thing
    )

  if result.state.thing != was.thing:
    result.state.wider = 0

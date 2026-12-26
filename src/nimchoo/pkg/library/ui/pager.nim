## A command's result shown on the terminal: printed, or with `nch --window` (`-w`), when it does not fit the terminal,
## in the window (`window`), which the keys move until `q`, laid out again when the terminal is resized; `nch` alone
## opens the window unless `--no-window` says not (`wantsWindow`: the command's default, then what was typed).  The work
## before the result (progress, warnings) is printed before the window opens, as usual.  When the window closes, its
## last page stays, the status line gives way to the text's last line, and the prompt comes after.  Output that is not
## a terminal and input that is not (no keys to read) get the text printed whole, as does a window not asked for: as
## the window would show it were it as large as the text (`window.whole`).  A command that pages through texts (the summary's
## things) opens the window, shows a text until a key asks for another (`n`, `p`) or to quit, reads that text, and so on
## (`openWindow`, `browse`, `closeWindow`).

import std/[options, sequtils, terminal]
import ../../../core/[globals, keys, line, markup, tabular, theme]
import ./[inset, keyhelp, laidout, screen, window]

{.push raises: [].}

const windowNote* = ~"with `nch -w`, on a terminal, a list that does not fit is shown in a window, with a cursor on one cell that the arrows and the mouse's wheel move, the window following it (text is selected with Shift held); `k` and `j` move the window a line, `h` and `l` sideways (the first column and the headings stay), space and PgUp a page, Home and End to the ends, the cursor kept in sight; `/` looks for a text (`n` and `p`: the next match, the one before; Esc ends it); `?` shows the keys, `q` or Esc leaves the last page on the screen; without it, the list is printed whole."
  ## what a listing's usage says of the window (a paragraph of its notes)

type Tabled* = object
  ## a result listed: what is said before its table, the table (at its natural width: laid out in a `boundless`
  ## room, each line with the row it shows: `ruledRows`), what is said after it, and its last line ("done: 40 of 1,121
  ## activities")
  before*: seq[Line]
  table*: Ruled
  after*: seq[Line]
  last*: Option[Line]

type Opened* = object ## the window, open on the terminal (the input raw)
  paint: Paint
  saved: Saved
  resizing: Resizing
  height: int
  sought: string ## the last text searched for, which `/` and Enter looks for again
  inset: Option[char]
    ## the key of the picture shown over every text that has it, until it is pressed again (`inset`)

func asksWindow*(choice: WindowChoice, byDefault: bool): bool =
  ## Whether the command line asks for the window: `--window`, or nothing said where the command opens it `byDefault`
  ## (`nch` alone), and not `--no-window`.
  case choice
  of wcDefault: byDefault
  of wcWindow: true
  of wcNoWindow: false

proc wantsWindow(g: Globals, byDefault: bool): bool =
  ## Whether the window may open: it is asked for (`asksWindow`), and stdout and stdin are terminals.
  g.window.asksWindow(byDefault) and g.terminal[osOut] and isatty(stdin)

proc openWindow*(g: Globals, byDefault: bool): Option[Opened] =
  ## The window opened, if it may be (`wantsWindow`).
  if not g.wantsWindow(byDefault):
    return
  let saved = rawInput()
  if saved.isNone:
    return
  some(
    Opened(
      paint: g.paintOf(osOut),
      saved: saved.get,
      resizing: startScreen(),
      height: windowSize().height,
    )
  )

proc closeWindow*(g: Globals, w: Opened, last: Option[Line]) =
  ## The window closed: its last page stays, `last` in place of the status line, the prompt after.
  endScreen(w.resizing, w.height)
  dropKeys()
  restoreInput(w.saved)
  if last.isSome:
    g.show(osOut, last.get)

type Left* = object ## why the window left a text, and where it was on it
  move*: Move
    ## `mvQuit`; `mvBack` (a text opened from another: `Around.path`); `mvNext`, `mvPrevious`, `mvFirst` or `mvLast`
    ## (when paging, `Around.place`); `mvEnter`, a thing to open (`opening`)
  view*: View ## where the window was, to come back to (`browse`'s `resume`)
  opening*: Option[Opening] ## with `mvEnter`, what Enter opens

proc browse*(
    w: var Opened,
    laid: LaidAs,
    around: Around,
    folds: var Choices,
    resume = none(View),
    on = none(Thing),
): Left =
  ## The text in the window from its top, the cursor at the first place in sight (or on the row of the thing `on`,
  ## `openedOn`; or where `resume` left it), until a key asks to leave it (`Left`).  Its sections as `folds` says, which
  ## the keys change (kept for the next text).
  var view = resume
  var search = none(Search)
  var keys = none(int) # (the first line of the keys shown, over the page: `keyhelp`)
  var said = none(Line)
    # (what a key of the text's own did, in the status line's place until the next key)
  var picture = none((Thing, Picture))
    # (the inset shown, drawn for `laidFor`, and what it is of)
  var laidFor = room(-1)
  var wheeled = false # (the last key was the mouse's wheel)
  while true:
    let size = windowSize()
    let room = room(size.width, w.paint.painting.drawing, rows = size.height)
    w.height = size.height
    if room != laidFor:
      view = some(
        if view.isSome:
          view.get.resized(room)
        elif on.isSome:
          openedOn(laid, folds, on.get, room)
        else:
          opened(laid, folds, room)
      )
      folds = view.get.showing.choices
      laidFor = room
      picture = none((Thing, Picture))
      if search.isSome:
        search = some(search.get.fitted(view.get, room))
    var now = view.get.stepped(mvStay, room)
      # (after a resize the window may be past the end, the cursor off its place)
    let help = now.showing.helpOf(around, search.isSome)
    let shownInset = around.insets.filterIt(w.inset == some(it.key))
    let at = now.pointing(room)
    let pictured =
      (if shownInset.len > 0: shownInset[0].shows(at.thing)
      else: none(Thing))
    let slow = pictured.isSome and (picture.isNone or picture.get[0] != pictured.get)
    if not ((wheeled or slow) and keyWaiting()):
      # (a wheel turned fast sends notches faster than pages are drawn, as does a key held down where each row has a
      # picture to be drawn: only where it comes to is)
      var shown = page(now.showing, now.at, around, room, now.cursor, search)
      let box = room.insetSize
      if pictured.isSome and box.isSome:
        let i = shownInset[0]
        if slow:
          picture =
            some((pictured.get, i.draw(pictured.get, box.get.columns, box.get.rows)))
        let name = (if at.thing == pictured: none(string)
        else: some(i.name))
        shown = shown.insetOver(now.titleOf(room), picture.get[1], at, name, room)
      if said.isSome:
        shown[^1] = said.get.asDrawn(room.drawing).truncated(room.columns)
      drawPage(
        (if keys.isSome: shown.helped(help, keys.get, room) else: shown),
        w.paint,
        size.width,
      )
    let key = nextKey()
    wheeled = key.kind in {kkWheelUp, kkWheelDown, kkWheelLeft, kkWheelRight}
    if key.kind != kkInterrupted:
      said = none(Line)
    if keys.isSome:
      if key.kind == kkInterrupted:
        continue
      let quits = key.kind == kkEnded or (key.kind == kkChar and key.c == '\x03')
      if not quits: # (any other key is the box's, `q` too)
        keys = keys.get.helpMoved(moveOf(key).linesDown(room), help, room)
        continue
    if search.isSome and search.get.typing:
      let after = search.get.keyed(now, key, w.sought, room)
      search = after.search
      now = after.view
      view = some(now)
      folds = now.showing.choices
      if search.isSome and not search.get.typing:
        w.sought = search.get.text
      if after.done:
        continue
    let own = around.own.filterIt(key.kind == kkChar and it.key == key.c)
    if own.len > 0:
      said = some(own[0].act())
      continue
    let pressed = around.insets.filterIt(key.kind == kkChar and it.key == key.c)
    if pressed.len > 0:
      if room.insetSize.isNone:
        said = some(~"<warn the window is too small for it>")
      else:
        w.inset = (if w.inset == some(key.c): none(char)
        else: some(key.c))
        picture = none((Thing, Picture))
        if w.inset.isSome and pressed[0].shows(at.thing).isNone:
          said = some(
            ~"<warn no {pressed[0].name} here>: it is of what the cursor's row names"
          )
      continue
    let m = settled(
      moveOf(key, around.place.isSome, search.isSome), now.at, now.showing.folded, room
    )
    let leaving = Left(move: m, view: now)
    case m
    of mvQuit:
      return leaving
    of mvKeys:
      keys = some(0)
    of mvSearch:
      search = some(now.searching(room))
    of mvMatchNext, mvMatchPrevious:
      view = some(now.matched(search.get, m, room))
      folds = view.get.showing.choices
      continue
    of mvBack:
      if search.isSome:
        search = none(Search)
        continue
      return (if around.path.len > 0: leaving
      else: Left(move: mvQuit, view: now))
    of mvEnter:
      let opening = now.opening
      if opening.isSome:
        return Left(move: mvEnter, view: now, opening: opening)
    of mvNext:
      if around.place.isSome and around.place.get.at + 1 < around.place.get.count:
        return leaving
    of mvPrevious, mvFirst:
      if around.place.isSome and around.place.get.at > 0:
        return leaving
    of mvLast:
      if around.place.isSome and around.place.get.at + 1 < around.place.get.count:
        return leaving
    else:
      discard
    view = some(now.stepped(m, room))
    folds = view.get.showing.choices
    if search.isSome and m == mvEnter:
      search = some(search.get.fitted(view.get, room)) # (a table sorted)

proc showText*(g: Globals, printed: seq[Line], laid: LaidOut, last: Option[Line]) =
  ## A result and its last line on stdout: `printed`, unless the window is asked for (`--window`: `wantsWindow`) and
  ## it does not fit the terminal; then in the window (`laid`), opening at its top.
  if g.wantsWindow(byDefault = false) and
      not fits(printed, last, g.room(osOut), windowSize().height):
    var w = openWindow(g, byDefault = false)
    if w.isSome:
      try:
        var folds = Choices() # (a result in no sections: nothing to fold)
        let sectionless = proc(room: Room, folds: Choices): Laid =
          laid(room)
        discard browse(w.get, sectionless, Around(last: last), folds)
      finally:
        closeWindow(g, w.get, last)
      return
  g.showAll(osOut, printed)
  if last.isSome:
    g.show(osOut, last.get)

proc printedOf*(laid: LaidOut, room: Room, terminal: bool): seq[Line] =
  ## A result printed as the window would show it were it as high as the text: to a terminal, laid out for its width
  ## (`room`: a table's gaps as the window's, so that a result that fits does not look otherwise than one that does
  ## not); elsewhere as large as the text (`boundless`: a table as `ruled` lays it out, nothing wrapped).
  laid(if terminal: room else: room.boundless).whole

proc showText*(g: Globals, laid: LaidOut, last: Option[Line]) =
  ## A result and its last line on stdout (`showText`), printed as `printedOf` says.
  showText(g, printedOf(laid, g.room(osOut), g.terminal[osOut]), laid, last)

func laidOf*(l: Tabled, room: Room): Laid =
  ## A result listed as the window shows it: what is said before and after wrapped to the room, the table with its
  ## headings (if it has them) and first column staying.
  textOf(l.before.mapIt(it.wrapped(room)).concat, room) & tableOf(l.table, room) &
    textOf(l.after.mapIt(it.wrapped(room)).concat, room)

proc showTabled*(g: Globals, l: Tabled) =
  ## A result listed (`showText`, `laidOf`).
  showText(
    g,
    proc(room: Room): Laid =
      laidOf(l, room),
    l.last,
  )

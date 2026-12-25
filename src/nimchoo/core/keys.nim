## Keys from the terminal, one at a time, with no Enter and no echo: what `ask` waits for and what the summary and the
## window (`ui/window`) move by.  The input is put in raw mode (`rawInput`) for as long as keys are wanted, and given back
## as it was (`restoreInput`).  The keys that are not characters (the arrows, PgUp, Home ...) come as escape sequences,
## each read whole (`keyOf`), in the forms terminals send (ESC [ 5 ~, ESC [ H, ESC O H, ESC [ 1 ; 2 C with a modifier:
## of the modifiers only Shift is kept, Ctrl and Alt are dropped; ESC [ < 64 ; column ; row M for the mouse, or in old terminals
## ESC [ M and three bytes);
## one that is not known is a key that does nothing (`kkOther`), never characters left to be read as keys.  Ctrl-C comes
## as a key (the signal is off while the input is
## raw), so that it is an answer, not the end of the program with the terminal left raw.  A signal that interrupts the wait
## (the window resized: `SIGWINCH`, when a handler is set for it) is a key of its own.

import std/[options, strutils]
when defined(posix):
  import std/[posix, termios]

{.push raises: [].}

type
  KeyKind* = enum
    kkChar ## a character: a letter, a digit, Enter (`\r`), Ctrl-C (`\x03`) ...
    kkLeft
    kkRight
    kkUp
    kkDown
    kkPageUp
    kkPageDown
    kkHome
    kkEnd
    kkBackTab ## Shift-Tab
    kkWheelUp
      ## the mouse's wheel, a notch (only while the mouse is reported: `ui/screen`)
    kkWheelDown
    kkWheelLeft
    kkWheelRight
    kkOther ## a sequence not known here (a function key, Insert ...), or a click
    kkInterrupted ## a signal interrupted the wait (the window resized)
    kkEnded ## the input ended

  Key* = object
    case kind*: KeyKind
    of kkChar:
      c*: char
    of kkLeft, kkRight, kkUp, kkDown, kkPageUp, kkPageDown, kkHome, kkEnd:
      shift*: bool ## held with Shift
    of kkBackTab, kkWheelUp, kkWheelDown, kkWheelLeft, kkWheelRight, kkOther,
        kkInterrupted, kkEnded:
      discard

  Saved* = Termios ## the terminal as it was, to give back

proc rawInput*(): Option[Saved] =
  ## Put the input in raw mode (no line editing, no echo, no signals from keys); the terminal as it was, to give back with
  ## `restoreInput`; none if the input is not a terminal.
  var saved: Termios
  if tcGetAttr(0, addr saved) != 0:
    return none(Saved)
  var raw = saved
  raw.c_lflag = raw.c_lflag and not (ICANON or ECHO or ISIG)
  raw.c_cc[VMIN] = 1.char
  raw.c_cc[VTIME] = 0.char
  if tcSetAttr(0, TCSANOW, addr raw) != 0:
    return none(Saved)
  some(saved)

proc restoreInput*(saved: Saved) =
  ## Give the terminal back as it was.
  var s = saved
  discard tcSetAttr(0, TCSANOW, addr s)

type
  Byte* = tuple[got: bool, c: char, interrupted: bool]
    ## what a read gave: a byte, or none because a signal interrupted it, or none because the input ended

  Bytes* = object ## where the bytes of keys come from (the terminal, or a test)
    read*: proc(): Byte {.closure, raises: [].}
    ready*: proc(): bool {.closure, raises: [].}
      ## whether another byte comes at once (the rest of an escape sequence does; Escape alone is followed by nothing)

func shifted(k: Key, modifier: string): Key =
  ## The key with Shift if the modifier (after `;`: 1 and the sum of Shift 1, Alt 2, Ctrl 4 ...) has it.
  result = k
  var m = 0
  try:
    m = parseInt(modifier)
  except ValueError:
    return
  if result.kind in {kkLeft, kkRight, kkUp, kkDown, kkPageUp, kkPageDown, kkHome, kkEnd}:
    result.shift = m > 1 and ((m - 1) and 1) == 1

func finalKey(final: char, number: string): Key =
  ## The key of an escape sequence by its last byte and its number (`5` of ESC [ 5 ~).
  case final
  of 'A':
    Key(kind: kkUp)
  of 'B':
    Key(kind: kkDown)
  of 'C':
    Key(kind: kkRight)
  of 'D':
    Key(kind: kkLeft)
  of 'H':
    Key(kind: kkHome)
  of 'F':
    Key(kind: kkEnd)
  of 'Z':
    Key(kind: kkBackTab)
  of '~':
    case number
    of "1", "7":
      Key(kind: kkHome)
    of "4", "8":
      Key(kind: kkEnd)
    of "5":
      Key(kind: kkPageUp)
    of "6":
      Key(kind: kkPageDown)
    else:
      Key(kind: kkOther)
  else:
    Key(kind: kkOther)

func mouseKey(button: int): Key =
  ## The key of a mouse's button as terminals number them (4, 8 and 16 added for Shift, Alt and Ctrl, which are dropped): the
  ## wheel's are 64 to 67.  A click is a key that does nothing.
  case button and not (4 or 8 or 16)
  of 64:
    Key(kind: kkWheelUp)
  of 65:
    Key(kind: kkWheelDown)
  of 66:
    Key(kind: kkWheelLeft)
  of 67:
    Key(kind: kkWheelRight)
  else:
    Key(kind: kkOther)

proc oldMouseKey(b: Bytes): Key =
  ## The key of ESC [ M and three bytes, the button (and 32), the column and the row, read whole.
  result = Key(kind: kkOther)
  var n = 0
  while n < 3:
    let next = b.read()
    if next.interrupted:
      continue
    if not next.got:
      return
    if n == 0:
      result = mouseKey(ord(next.c) - 32)
    inc n

proc keyOf*(b: Bytes): Key =
  ## The next key from the bytes: a character, or an escape sequence read whole (CSI: ESC [, parameters 0x30-0x3F,
  ## intermediates 0x20-0x2F, a final byte 0x40-0x7E; SS3: ESC O and one byte).  Escape alone is Escape.
  let first = b.read()
  if first.interrupted:
    return Key(kind: kkInterrupted)
  if not first.got:
    return Key(kind: kkEnded)
  if first.c != '\e' or not b.ready():
    return Key(kind: kkChar, c: first.c)
  let second = b.read()
  if not second.got:
    return Key(kind: kkChar, c: '\e')
  case second.c
  of 'O':
    if not b.ready():
      return Key(kind: kkChar, c: '\e')
    let third = b.read()
    if not third.got:
      return Key(kind: kkChar, c: '\e')
    return finalKey(third.c, "")
  of '[':
    var params = ""
    while true:
      let next = b.read()
      if next.interrupted:
        continue
          # (a resize in the middle of a sequence: the rest of it is still to come)
      if not next.got:
        return Key(kind: kkOther)
      case next.c
      of '\x30' .. '\x3F', '\x20' .. '\x2F':
        params.add next.c
      of '\x40' .. '\x7E':
        if next.c == 'M' and params.len == 0:
          return b.oldMouseKey
        let parts = params.split(';')
        if next.c in {'M', 'm'} and params.startsWith('<'):
          try:
            return mouseKey(parseInt(parts[0][1 ..^ 1]))
          except ValueError:
            return Key(kind: kkOther)
        return finalKey(next.c, parts[0]).shifted(
            if parts.len > 1:
              parts[1]
            else:
              ""
          )
      else:
        return Key(kind: kkOther) # (not a sequence after all)
  else:
    return Key(kind: kkOther) # (Alt and a key, ESC and a character: not used)

proc terminalByte(): Byte =
  var c: char
  let n = read(0, addr c, 1)
  if n == 1:
    (true, c, false)
  elif n < 0 and errno == EINTR:
    (false, '\0', true)
  else:
    (false, '\0', false)

proc terminalReady(): bool =
  var fd = TPollfd(fd: 0, events: POLLIN)
  poll(addr fd, 1, 30) > 0

proc keyWaiting*(): bool =
  ## Whether a key has come that is not yet read.
  var fd = TPollfd(fd: 0, events: POLLIN)
  poll(addr fd, 1, 0) > 0

proc dropKeys*() =
  ## Forget the keys that have come and are not yet read (the last of a wheel still turning, which would be typed at the
  ## prompt).
  discard tcFlush(0, TCIFLUSH)

proc nextKey*(): Key =
  ## The next key from the terminal, the input being raw (`rawInput`).
  keyOf(Bytes(read: terminalByte, ready: terminalReady))

proc readKey*(): Option[char] =
  ## One key from the terminal, the input raw only while it is read: a character (an arrow or another sequence is Escape);
  ## none if the input ended or is not a terminal.
  let saved = rawInput()
  if saved.isNone:
    return none(char)
  try:
    let k = nextKey()
    case k.kind
    of kkChar:
      some(k.c)
    of kkLeft, kkRight, kkUp, kkDown, kkPageUp, kkPageDown, kkHome, kkEnd, kkBackTab,
        kkWheelUp, kkWheelDown, kkWheelLeft, kkWheelRight, kkOther:
      some('\e')
    of kkInterrupted, kkEnded:
      none(char)
  finally:
    restoreInput(saved.get)

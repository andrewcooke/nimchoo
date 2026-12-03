## Keys from the terminal, one at a time, with no Enter and no echo: what `ask` waits for and what the summary moves by.
## The input is put in raw mode (`rawInput`) for as long as keys are wanted, and given back as it was (`restoreInput`).  The
## arrows come as escape sequences (ESC [ C ...), read whole; Ctrl-C comes as a key (the signal is off while the input is
## raw), so that it is an answer, not the end of the program with the terminal left raw.  A signal that interrupts the wait
## (the window resized: `SIGWINCH`, when a handler is set for it) is a key of its own.

import std/options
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
    kkInterrupted ## a signal interrupted the wait (the window resized)
    kkEnded ## the input ended

  Key* = object
    case kind*: KeyKind
    of kkChar:
      c*: char
    of kkLeft, kkRight, kkUp, kkDown, kkInterrupted, kkEnded:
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

proc keyOf*(b: Bytes): Key =
  ## The next key from the bytes.
  let first = b.read()
  if first.interrupted:
    return Key(kind: kkInterrupted)
  if not first.got:
    return Key(kind: kkEnded)
  if first.c != '\e' or not b.ready():
    return Key(kind: kkChar, c: first.c)
  let second = b.read()
  if not second.got or second.c notin {'[', 'O'} or not b.ready():
    return Key(kind: kkChar, c: '\e')
  let third = b.read()
  if not third.got:
    return Key(kind: kkChar, c: '\e')
  case third.c
  of 'A':
    Key(kind: kkUp)
  of 'B':
    Key(kind: kkDown)
  of 'C':
    Key(kind: kkRight)
  of 'D':
    Key(kind: kkLeft)
  else:
    Key(kind: kkChar, c: '\e')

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
    of kkLeft, kkRight, kkUp, kkDown:
      some('\e')
    of kkInterrupted, kkEnded:
      none(char)
  finally:
    restoreInput(saved.get)

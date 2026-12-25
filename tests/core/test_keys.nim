import std/unittest
import nimchoo/core/keys

proc keysOf(text: string, interrupted = false): seq[Key] =
  ## The keys the bytes of `text` make (then the end of the input, or an interruption).
  var i = 0
  let b = Bytes(
    read: proc(): Byte =
      if i < text.len:
        inc i
        (true, text[i - 1], false)
      else:
        (false, '\0', interrupted),
    ready: proc(): bool =
      i < text.len,
  )
  while true:
    let k = keyOf(b)
    result.add k
    if k.kind in {kkEnded, kkInterrupted}:
      break

suite "keys: from bytes":
  test "characters, the arrows as their sequences, then the end":
    let ks = keysOf("q\e[C\e[D\eOA\e[B\r")
    check ks.len == 7
    check ks[0].kind == kkChar and ks[0].c == 'q'
    check ks[1].kind == kkRight and ks[2].kind == kkLeft
    check ks[3].kind == kkUp and ks[4].kind == kkDown
    check ks[5].kind == kkChar and ks[5].c == '\r'
    check ks[6].kind == kkEnded
  test "Escape alone is Escape":
    let ks = keysOf("\e")
    check ks[0].kind == kkChar and ks[0].c == '\e' and ks[1].kind == kkEnded
  test "PgUp, PgDn, Home, End and Shift-Tab, in the forms terminals send them":
    for (text, kind) in [
      ("\e[5~", kkPageUp),
      ("\e[6~", kkPageDown),
      ("\e[H", kkHome),
      ("\e[1~", kkHome),
      ("\e[7~", kkHome),
      ("\eOH", kkHome),
      ("\e[F", kkEnd),
      ("\e[4~", kkEnd),
      ("\e[8~", kkEnd),
      ("\eOF", kkEnd),
      ("\e[Z", kkBackTab),
    ]:
      let ks = keysOf(text)
      check ks.len == 2 and ks[0].kind == kind and ks[1].kind == kkEnded
  test "a sequence with a modifier is its key, with Shift kept and Ctrl and Alt dropped":
    let ctrl = keysOf("\e[1;5C")[0]
    check ctrl.kind == kkRight and not ctrl.shift
    for (text, kind) in [
      ("\e[1;2D", kkLeft),
      ("\e[1;2C", kkRight),
      ("\e[1;2H", kkHome),
      ("\e[1;2F", kkEnd),
      ("\e[1;6C", kkRight),
      ("\e[5;2~", kkPageUp),
    ]:
      let k = keysOf(text)[0]
      check k.kind == kind and k.shift # (2: Shift; 6: Shift and Ctrl)
    check not keysOf("\e[1;3D")[0].shift and not keysOf("\e[D")[0].shift # (Alt; none)
  test "an unknown sequence is read whole, a key that does nothing: nothing of it is left to be read as characters":
    for text in ["\e[15~", "\e[2~", "\e[1;2P", "\eOP"]:
      let ks = keysOf(text & "q")
      check ks.len == 3
      check ks[0].kind == kkOther
      check ks[1].kind == kkChar and ks[1].c == 'q'
  test "the mouse's wheel, in both forms terminals send, with any modifier; a click is a key that does nothing; all read whole":
    for (text, kind) in [
      ("\e[<64;10;5M", kkWheelUp),
      ("\e[<65;210;50M", kkWheelDown),
      ("\e[<66;1;1M", kkWheelLeft),
      ("\e[<67;1;1M", kkWheelRight),
      ("\e[<69;1;1M", kkWheelDown), # (with Shift)
      ("\e[<0;10;5M", kkOther),
      ("\e[<0;10;5m", kkOther), # (let go)
      ("\e[<;M", kkOther),
      ("\e[M`!!", kkWheelUp),
      ("\e[Maqq", kkWheelDown),
      ("\e[M qq", kkOther),
    ]:
      let ks = keysOf(text & "q")
      check ks.len == 3 and ks[0].kind == kind
      check ks[1].kind == kkChar and ks[1].c == 'q'
    check keysOf("\e[M`")[^1].kind == kkEnded # (cut short)
  test "an interrupted wait is a key of its own":
    check keysOf("", interrupted = true)[0].kind == kkInterrupted
